import AppKit
import ServiceManagement
import SwiftUI

/// หมวดในหน้าตั้งค่า — ใช้ไอคอนชุดเดียวกับปุ่มลัดใน dashboard
enum SettingsSection: String, CaseIterable, Identifiable {
    case general, temperature, battery, clipboard, colorPicker, cleaningLock

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "ทั่วไป"
        case .temperature: "อุณหภูมิ & RAM"
        case .battery: "แบตเตอรี่"
        case .clipboard: "Clipboard"
        case .colorPicker: "เลือกสี"
        case .cleaningLock: "ล็อกคีย์บอร์ด"
        }
    }

    /// ชื่อ SF Symbol
    var icon: String {
        switch self {
        case .general: "gearshape.fill"
        case .temperature: "thermometer.medium"
        case .battery: "battery.100.bolt"
        case .clipboard: "doc.on.clipboard.fill"
        case .colorPicker: "eyedropper.halffull"
        case .cleaningLock: "keyboard.fill"
        }
    }

    var color: Color {
        switch self {
        case .general: .gray
        case .temperature: .orange
        case .battery: .green
        case .clipboard: .blue
        case .colorPicker: .pink
        case .cleaningLock: .teal
        }
    }
}

/// สิ่งที่หน้าตั้งค่าต้องใช้จากส่วนอื่นของแอป
struct SettingsContext {
    let clipboard: ClipboardManager
    let colorPicker: ColorPickerController
    let battery: BatteryManager
    let keyboard: KeyboardInterceptor
    let pickColor: @MainActor () -> Void
    let startCleaningLock: @MainActor () -> Void
    let showAbout: @MainActor () -> Void
    /// รายชื่อเซ็นเซอร์ของเครื่องนี้ (หน้าตั้งรอบการอ่าน)
    let sensors: @MainActor () -> [SensorDescriptor]
}

@MainActor
final class SettingsNavigation: ObservableObject {
    @Published var selection: SettingsSection? = .general
}

/// หน้าต่าง "ตั้งค่า MacHub"
@MainActor
final class SettingsWindowController {
    private let navigation = SettingsNavigation()
    private let window: HostingWindow

    init(context: SettingsContext) {
        let navigation = navigation
        window = HostingWindow(
            title: "ตั้งค่า MacHub",
            size: CGSize(width: 820, height: 600),
            style: [.titled, .closable, .miniaturizable, .resizable],
            configure: { window in
                window.minSize = CGSize(width: 700, height: 460)
                window.appearance = NSAppearance(named: .aqua)  // ธีม iOS 6 → แถบหัวหน้าต่างสว่างเสมอ
            },
            content: { SettingsView(navigation: navigation, context: context) }
        )
    }

    func show(_ section: SettingsSection? = nil) {
        if let section { navigation.selection = section }
        window.show()
    }
}

// MARK: - หน้าตา (ธีม iOS 6 แบบ Settings ของ iPad: รายการซ้าย รายละเอียดขวา)

struct SettingsView: View {
    @ObservedObject var navigation: SettingsNavigation
    let context: SettingsContext

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(selection: $navigation.selection)
                .frame(width: 250)
            Classic.navBorder.frame(width: 1)
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(PinstripeBackground())
        .toggleStyle(ClassicSwitchStyle())
        .buttonStyle(ClassicButtonStyle())
        .environment(\.colorScheme, .light)  // ธีม iOS 6 มีแต่โหมดสว่าง
    }

    @ViewBuilder
    private var detail: some View {
        switch navigation.selection ?? .general {
        case .general: GeneralSettingsView(context: context)
        case .temperature: TemperatureSettingsView(sensors: context.sensors())
        case .battery: BatterySettingsView(manager: context.battery)
        case .clipboard: ClipboardSettingsView(clipboard: context.clipboard)
        case .colorPicker: ColorPickerSettingsView(context: context, colors: context.colorPicker.state)
        case .cleaningLock: CleaningLockSettingsView(context: context)
        }
    }
}

/// รายการหมวดด้านซ้าย (แถวที่เลือกเป็นพื้นฟ้า)
private struct SettingsSidebar: View {
    @Binding var selection: SettingsSection?

    var body: some View {
        VStack(spacing: 0) {
            ClassicNavBar(title: "ตั้งค่า")
            ScrollView {
                ClassicSection {
                    ForEach(Array(SettingsSection.allCases.enumerated()), id: \.element) { index, section in
                        if index > 0 { ClassicDivider() }
                        Button { selection = section } label: { SectionIconLabel(section: section) }
                            .buttonStyle(ClassicRowButtonStyle(isSelected: selection == section))
                    }
                }
                .padding(10)
            }
        }
    }
}

/// ไอคอนมันวาว + ชื่อหมวด
struct SectionIconLabel: View {
    let section: SettingsSection

    var body: some View {
        HStack(spacing: 10) {
            ClassicIcon(symbol: section.icon, color: section.color)
            Text(section.title)
        }
    }
}

/// โครงของทุกหน้า: แถบชื่อหมวดด้านบน + คำอธิบาย + กล่องต่างๆ (เลื่อนได้)
struct SettingsPage<Content: View>: View {
    let section: SettingsSection
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            ClassicNavBar(title: section.title)
            ScrollView {
                VStack(spacing: 18) {
                    ClassicFooter(text: subtitle)
                    content
                }
                .frame(maxWidth: 520)
                .padding(16)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// ข้อความอธิบายตัวเล็ก (ใช้ภายในแถว)
func caption(_ text: String) -> some View {
    Text(text)
        .font(Classic.font(11))
        .foregroundStyle(Classic.headerText)
        .fixedSize(horizontal: false, vertical: true)
}

// MARK: - ทั่วไป

private struct GeneralSettingsView: View {
    let context: SettingsContext

    @State private var launchAtLogin = false

    var body: some View {
        SettingsPage(section: .general, subtitle: "การเริ่มต้นแอปและสิทธิ์ที่ต้องใช้") {
            ClassicSection(header: "การเริ่มต้น") {
                Toggle("เปิดอัตโนมัติตอนเข้าเครื่อง", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
                .classicRow()
            }
            PermissionSection(keyboard: context.keyboard)
            ClassicSection(header: "ปุ่มลัด") {
                ClassicValueRow(title: "เปิดประวัติ Clipboard", value: HotKey.clipboard.display)
                ClassicDivider()
                ClassicValueRow(title: "เลือกสีจากหน้าจอ", value: HotKey.colorPicker.display)
                ClassicDivider()
                ClassicValueRow(title: "ดูคีย์ลัดของ Mac", value: HotKey.shortcuts.display)
            }
            ClassicSection {
                Button { context.showAbout() } label: {
                    HStack {
                        Text("เกี่ยวกับผู้สร้าง")
                        Spacer()
                        ClassicChevron()
                    }
                }
                .buttonStyle(ClassicRowButtonStyle())
            }
        }
        // อ่านใหม่ตอนเปิดหน้า และตอนผู้ใช้กลับมาที่หน้าต่าง (แทนการ poll ทุก 2 วินาที)
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in refresh() }
    }

    private func refresh() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("MacHub: ตั้งค่าเปิดอัตโนมัติไม่สำเร็จ: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// สถานะสิทธิ์ Accessibility (อัปเดตเองทันทีที่ได้สิทธิ์)
private struct PermissionSection: View {
    @ObservedObject var keyboard: KeyboardInterceptor

    var body: some View {
        ClassicSection(header: "สิทธิ์",
                       footer: "ต้องใช้สำหรับปุ่มลัด (\(HotKey.clipboard.display), \(HotKey.colorPicker.display), \(HotKey.shortcuts.display)) และการล็อกคีย์บอร์ด") {
            HStack {
                if keyboard.isRunning {
                    Label("ได้รับสิทธิ์ Accessibility แล้ว", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Label("ยังไม่ได้สิทธิ์ Accessibility", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                Spacer()
                Button("เปิด System Settings") { Permissions.openAccessibilitySettings() }
            }
            .classicRow()
        }
    }
}

// MARK: - อุณหภูมิ & RAM

private struct TemperatureSettingsView: View {
    let sensors: [SensorDescriptor]
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .temperature, subtitle: "สิ่งที่แสดงบน status bar") {
            ClassicSection(header: "Status bar", footer: Self.footer) {
                Toggle("แสดงอุณหภูมิจุดที่ร้อนที่สุด", isOn: $settings.showTemperatureInBar).classicRow()
                ClassicDivider()
                Toggle("แสดง RAM ที่ใช้อยู่", isOn: $settings.showRAMInBar).classicRow()
                ClassicDivider()
                Toggle("โหมดกะทัดรัด (ซ่อนไอคอน เหลือแค่ตัวเลข)", isOn: $settings.compactStatusBar).classicRow()
            }
            SensorIntervalSettings(sensors: sensors)
        }
    }

    private static let footer = "เปิดทั้งสองอย่าง = 2 บรรทัด (อุณหภูมิบน RAM ล่าง) · ปิดทั้งสองอย่าง = แสดงแค่ไอคอน\n"
        + "โหมดกะทัดรัดช่วยประหยัดที่บน menu bar ไม่ให้ไอคอนแอปอื่นล้นเข้าไปใต้ติ่งกล้อง\n"
        + "ตัวเลขเป็นสีส้มเมื่อถึง \(AppConstants.warmThreshold.celsiusText(decimals: 0))"
        + " · พื้นแดงและเปลวไฟเมื่อถึง \(AppConstants.hotThreshold.celsiusText(decimals: 0))"
}

// MARK: - Clipboard

private struct ClipboardSettingsView: View {
    @ObservedObject var clipboard: ClipboardManager
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .clipboard, subtitle: "เก็บประวัติข้อความ รูป และไฟล์ที่ copy") {
            ClassicSection(footer: "ปุ่มลัด \(HotKey.clipboard.display) · ปิดแล้วจะหยุดเก็บประวัติและปุ่มลัดจะใช้ไม่ได้") {
                Toggle("เปิดใช้ประวัติ Clipboard", isOn: $settings.clipboardEnabled).classicRow()
            }
            ClassicSection(header: "ประวัติ") {
                ClassicPickerRow(title: "จำนวนรายการสูงสุด", selection: $settings.clipboardMaxItems) {
                    ForEach(AppSettings.clipboardMaxItemsChoices, id: \.self) { Text("\($0) รายการ").tag($0) }
                }
                ClassicDivider()
                HStack {
                    Text("ตอนนี้มี \(clipboard.items.count) รายการ")
                    Spacer()
                    Button("ล้างประวัติ", role: .destructive) { clipboard.clear() }
                        .disabled(clipboard.items.isEmpty)
                }
                .classicRow()
            }
            .disabled(!settings.clipboardEnabled)
        }
    }
}

// MARK: - เลือกสี

private struct ColorPickerSettingsView: View {
    let context: SettingsContext
    @ObservedObject var colors: ColorPickerState
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .colorPicker, subtitle: "ดูดสีจากหน้าจอ แล้ว copy เป็น HEX / RGB / HSL") {
            ClassicSection(footer: "ปุ่มลัด \(HotKey.colorPicker.display)") {
                Toggle("เปิดใช้การเลือกสี", isOn: $settings.colorPickerEnabled).classicRow()
            }
            ClassicSection {
                HStack {
                    Button("เลือกสีตอนนี้") { context.pickColor() }
                    Spacer()
                    Button("ล้างประวัติสี (\(colors.history.count))", role: .destructive) {
                        context.colorPicker.clearHistory()
                    }
                    .disabled(colors.history.isEmpty)
                }
                .classicRow()
            }
            .disabled(!settings.colorPickerEnabled)
        }
    }
}

// MARK: - ล็อกคีย์บอร์ด

private struct CleaningLockSettingsView: View {
    let context: SettingsContext
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .cleaningLock, subtitle: "ล็อกคีย์บอร์ดชั่วคราวเพื่อเช็ดทำความสะอาด") {
            ClassicSection {
                Toggle("เปิดใช้การล็อกคีย์บอร์ด", isOn: $settings.cleaningLockEnabled).classicRow()
            }
            ClassicSection(footer: "ปลดล็อกก่อนเวลาได้โดยเอาเมาส์กด \"เสร็จแล้ว\"") {
                ClassicPickerRow(title: "ปลดล็อกอัตโนมัติหลัง", selection: $settings.cleaningLockDuration) {
                    ForEach(AppSettings.cleaningLockDurationChoices, id: \.self) {
                        Text(AppSettings.durationText($0)).tag($0)
                    }
                }
                ClassicDivider()
                HStack {
                    Spacer()
                    Button("เริ่มล็อกตอนนี้") { context.startCleaningLock() }
                }
                .classicRow()
            }
            .disabled(!settings.cleaningLockEnabled)
        }
    }
}
