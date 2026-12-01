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
            size: CGSize(width: 720, height: 560),
            style: [.titled, .closable, .miniaturizable, .resizable],
            configure: { $0.minSize = CGSize(width: 640, height: 420) },
            content: { SettingsView(navigation: navigation, context: context) }
        )
    }

    func show(_ section: SettingsSection? = nil) {
        if let section { navigation.selection = section }
        window.show()
    }
}

// MARK: - หน้าตา

struct SettingsView: View {
    @ObservedObject var navigation: SettingsNavigation
    let context: SettingsContext

    var body: some View {
        HStack(spacing: 0) {
            List(SettingsSection.allCases, selection: $navigation.selection) { section in
                SectionIconLabel(section: section)
                    .tag(section)
            }
            .listStyle(.sidebar)
            .frame(width: 200)

            Divider()

            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch navigation.selection ?? .general {
        case .general: GeneralSettingsView(context: context)
        case .temperature: TemperatureSettingsView()
        case .battery: BatterySettingsView(manager: context.battery)
        case .clipboard: ClipboardSettingsView(clipboard: context.clipboard)
        case .colorPicker: ColorPickerSettingsView(context: context, colors: context.colorPicker.state)
        case .cleaningLock: CleaningLockSettingsView(context: context)
        }
    }
}

/// ไอคอนในกรอบสี่เหลี่ยมมนสีๆ แบบ System Settings
private struct SectionIcon: View {
    let section: SettingsSection
    let size: CGFloat

    var body: some View {
        Image(systemName: section.icon)
            .font(.system(size: size / 2, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(section.color.gradient, in: RoundedRectangle(cornerRadius: size / 4))
    }
}

/// รายการในแถบด้านซ้าย
struct SectionIconLabel: View {
    let section: SettingsSection

    var body: some View {
        Label { Text(section.title) } icon: { SectionIcon(section: section, size: 22) }
    }
}

/// หัวข้อด้านบนของแต่ละหน้า
private struct SectionHeader: View {
    let section: SettingsSection
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            SectionIcon(section: section, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(section.title).font(.title3.weight(.semibold))
                caption(subtitle)
            }
        }
        .padding(.vertical, 4)
    }
}

/// โครงของทุกหน้า: หัวข้อ + เนื้อหาใน Form แบบ grouped
struct SettingsPage<Content: View>: View {
    let section: SettingsSection
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        Form {
            Section { SectionHeader(section: section, subtitle: subtitle) }
            content
        }
        .formStyle(.grouped)
    }
}

/// ข้อความอธิบายตัวเล็กสีจาง
func caption(_ text: String) -> some View {
    Text(text).font(.caption).foregroundStyle(.secondary)
}

// MARK: - ทั่วไป

private struct GeneralSettingsView: View {
    let context: SettingsContext

    @State private var launchAtLogin = false

    var body: some View {
        SettingsPage(section: .general, subtitle: "การเริ่มต้นแอปและสิทธิ์ที่ต้องใช้") {
            Section("การเริ่มต้น") {
                Toggle("เปิดอัตโนมัติตอนเข้าเครื่อง", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
            }
            PermissionSection(keyboard: context.keyboard)
            Section("ปุ่มลัด") {
                LabeledContent("เปิดประวัติ Clipboard", value: HotKey.clipboard.display)
                LabeledContent("เลือกสีจากหน้าจอ", value: HotKey.colorPicker.display)
                LabeledContent("ดูคีย์ลัดของ Mac", value: HotKey.shortcuts.display)
            }
            Section {
                Button("เกี่ยวกับผู้สร้าง…") { context.showAbout() }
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
        Section {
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
            caption("ต้องใช้สำหรับปุ่มลัด (\(HotKey.clipboard.display), \(HotKey.colorPicker.display), \(HotKey.shortcuts.display)) และการล็อกคีย์บอร์ด")
        } header: {
            Text("สิทธิ์")
        }
    }
}

// MARK: - อุณหภูมิ & RAM

private struct TemperatureSettingsView: View {
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .temperature, subtitle: "สิ่งที่แสดงบน status bar") {
            Section {
                Toggle("แสดงอุณหภูมิจุดที่ร้อนที่สุด", isOn: $settings.showTemperatureInBar)
                Toggle("แสดง RAM ที่ใช้อยู่", isOn: $settings.showRAMInBar)
                caption("เปิดทั้งสองอย่าง = 2 บรรทัด (อุณหภูมิบน RAM ล่าง) · ปิดทั้งสองอย่าง = แสดงแค่ไอคอน\n"
                        + "ตัวเลขเป็นสีส้มเมื่อถึง \(AppConstants.warmThreshold.celsiusText(decimals: 0))"
                        + " · พื้นแดงและเปลวไฟเมื่อถึง \(AppConstants.hotThreshold.celsiusText(decimals: 0))")
            } header: {
                Text("Status bar")
            }
        }
    }
}

// MARK: - Clipboard

private struct ClipboardSettingsView: View {
    @ObservedObject var clipboard: ClipboardManager
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .clipboard, subtitle: "เก็บประวัติข้อความ รูป และไฟล์ที่ copy") {
            Section {
                Toggle("เปิดใช้ประวัติ Clipboard", isOn: $settings.clipboardEnabled)
                caption("ปุ่มลัด \(HotKey.clipboard.display) · ปิดแล้วจะหยุดเก็บประวัติและปุ่มลัดจะใช้ไม่ได้")
            }
            Section {
                Picker("จำนวนรายการสูงสุด", selection: $settings.clipboardMaxItems) {
                    ForEach(AppSettings.clipboardMaxItemsChoices, id: \.self) { Text("\($0) รายการ").tag($0) }
                }
                HStack {
                    Text("ตอนนี้มี \(clipboard.items.count) รายการ")
                    Spacer()
                    Button("ล้างประวัติ", role: .destructive) { clipboard.clear() }
                        .disabled(clipboard.items.isEmpty)
                }
            } header: {
                Text("ประวัติ")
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
            Section {
                Toggle("เปิดใช้การเลือกสี", isOn: $settings.colorPickerEnabled)
                caption("ปุ่มลัด \(HotKey.colorPicker.display)")
            }
            Section {
                HStack {
                    Button("เลือกสีตอนนี้") { context.pickColor() }
                    Spacer()
                    Button("ล้างประวัติสี (\(colors.history.count))", role: .destructive) {
                        context.colorPicker.clearHistory()
                    }
                    .disabled(colors.history.isEmpty)
                }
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
            Section {
                Toggle("เปิดใช้การล็อกคีย์บอร์ด", isOn: $settings.cleaningLockEnabled)
            }
            Section {
                Picker("ปลดล็อกอัตโนมัติหลัง", selection: $settings.cleaningLockDuration) {
                    ForEach(AppSettings.cleaningLockDurationChoices, id: \.self) {
                        Text(AppSettings.durationText($0)).tag($0)
                    }
                }
                caption("ปลดล็อกก่อนเวลาได้โดยเอาเมาส์กด \"เสร็จแล้ว\"")
                Button("เริ่มล็อกตอนนี้") { context.startCleaningLock() }
            }
            .disabled(!settings.cleaningLockEnabled)
        }
    }
}
