import AppKit
import ServiceManagement
import SwiftUI

/// หมวดในหน้าตั้งค่า (ลำดับใน enum = ลำดับใน sidebar) — ใช้ไอคอนชุดเดียวกับปุ่มลัดใน dashboard
/// ทุกฟีเจอร์มีหน้าของตัวเอง: ① เปิด/ปิด ② คีย์ลัด ③ ค่าตั้งเฉพาะ ④ ปุ่มเปิดตอนนี้
enum SettingsSection: String, CaseIterable, Identifiable {
    case general, hotkeys, temperature, battery, cleaner, clipboard, colorPicker, cleaningLock, macShortcuts

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: L("ทั่วไป", "General")
        case .hotkeys: L("คีย์ลัด", "Shortcuts")
        case .cleaner: L("ล้างเครื่อง", "Clean My Mac")
        case .macShortcuts: L("คีย์ลัดของ Mac", "Mac Shortcuts")
        case .temperature: L("อุณหภูมิ & RAM", "Temperature & RAM")
        case .battery: L("แบตเตอรี่", "Battery")
        case .clipboard: "Clipboard"
        case .colorPicker: L("เลือกสี", "Color Picker")
        case .cleaningLock: L("ล็อกคีย์บอร์ด", "Keyboard Lock")
        }
    }

    /// ชื่อ SF Symbol
    var icon: String {
        switch self {
        case .general: "gearshape.fill"
        case .hotkeys: "command"
        case .cleaner: "sparkles"
        case .macShortcuts: "list.bullet.rectangle.fill"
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
        case .hotkeys: .indigo
        case .cleaner: .purple
        case .macShortcuts: .brown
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
    /// ปุ่ม "เปิด … ตอนนี้" ท้ายหน้าฟีเจอร์
    let openClipboard: @MainActor () -> Void
    let openCleaner: @MainActor () -> Void
}

/// ไปหมวดอื่นในหน้าตั้งค่า (เช่น กด "เปลี่ยน…" ที่แถวคีย์ลัด → ไปหน้าคีย์ลัด)
typealias SettingsNavigate = @MainActor (SettingsSection) -> Void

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
            title: L("ตั้งค่า MacHub", "MacHub Settings"),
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
        let navigate: SettingsNavigate = { [navigation] in navigation.selection = $0 }
        switch navigation.selection ?? .general {
        case .general: GeneralSettingsView(context: context)
        case .hotkeys: HotKeysSettingsView(keyboard: context.keyboard, navigate: navigate)
        case .temperature: TemperatureSettingsView(sensors: context.sensors())
        case .battery: BatterySettingsView(manager: context.battery)
        case .cleaner: CleanerSettingsView(open: context.openCleaner, navigate: navigate)
        case .clipboard: ClipboardSettingsView(clipboard: context.clipboard, open: context.openClipboard, navigate: navigate)
        case .colorPicker: ColorPickerSettingsView(context: context, colors: context.colorPicker.state, navigate: navigate)
        case .cleaningLock: CleaningLockSettingsView(context: context, navigate: navigate)
        case .macShortcuts: MacShortcutsSettingsView()
        }
    }
}

/// รายการหมวดด้านซ้าย (แถวที่เลือกเป็นพื้นฟ้า)
private struct SettingsSidebar: View {
    @Binding var selection: SettingsSection?

    var body: some View {
        VStack(spacing: 0) {
            ClassicNavBar(title: L("ตั้งค่า", "Settings"))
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
    @ObservedObject private var settings = AppSettings.shared

    @State private var launchAtLogin = false

    var body: some View {
        SettingsPage(section: .general, subtitle: L("ภาษา การเริ่มต้นแอป และสิทธิ์ที่ต้องใช้", "Language, startup and required permissions")) {
            languageSection
            ClassicSection(header: L("การเริ่มต้น", "Startup")) {
                Toggle(L("เปิดอัตโนมัติตอนเข้าเครื่อง", "Open at login"), isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }
                ))
                .classicRow()
            }
            PermissionSection(keyboard: context.keyboard)
            ClassicSection {
                Button { context.showAbout() } label: {
                    HStack {
                        Text(L("เกี่ยวกับผู้สร้าง", "About the developer"))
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

    /// เลือกภาษา: ตามระบบ / ไทย / English — เปลี่ยนแล้วทุกหน้าต่างเปลี่ยนภาษาทันที
    private var languageSection: some View {
        ClassicSection(header: L("ภาษา", "Language")) {
            ClassicPickerRow(title: L("ภาษาของแอป", "App language"), selection: $settings.language) {
                ForEach(AppLanguage.allCases) { Text($0.menuTitle).tag($0) }
            }
        }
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
            NSLog("MacHub: failed to set open-at-login: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

/// สถานะสิทธิ์ทั้งหมดที่แอปใช้ (Accessibility อัปเดตเองทันที / Full Disk Access เช็กใหม่ตอนกลับมาที่แอป)
private struct PermissionSection: View {
    @ObservedObject var keyboard: KeyboardInterceptor
    @State private var hasDiskAccess = Permissions.hasFullDiskAccess

    var body: some View {
        ClassicSection(header: L("สิทธิ์", "Permissions"),
                       footer: L("Accessibility: คีย์ลัดและการล็อกคีย์บอร์ด · Full Disk Access: ให้ล้างเครื่องสแกนแคช log และถังขยะได้ครบ",
                                 "Accessibility: shortcuts and the keyboard lock · Full Disk Access: lets Clean My Mac fully scan caches, logs and Trash")) {
            PermissionRow(title: "Accessibility", granted: keyboard.isRunning, open: Permissions.openAccessibilitySettings)
            ClassicDivider()
            PermissionRow(title: "Full Disk Access", granted: hasDiskAccess, open: Permissions.openFullDiskAccessSettings)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            hasDiskAccess = Permissions.hasFullDiskAccess
        }
    }
}

/// แถว "ชื่อสิทธิ์ ........ ✓ ได้รับแล้ว" หรือ "⚠︎ ยังไม่ได้ [เปิด System Settings]"
private struct PermissionRow: View {
    let title: String
    let granted: Bool
    let open: @MainActor () -> Void

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            if granted {
                Label(L("ได้รับแล้ว", "Granted"), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Label(L("ยังไม่ได้", "Not granted"), systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Button(L("เปิด System Settings", "Open System Settings")) { open() }
            }
        }
        .classicRow()
    }
}

// MARK: - อุณหภูมิ & RAM

private struct TemperatureSettingsView: View {
    let sensors: [SensorDescriptor]
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .temperature, subtitle: L("สิ่งที่แสดงบน status bar และ dashboard และรอบการอ่านค่า", "What the menu bar and dashboard show, and how often sensors are read")) {
            ClassicSection(header: "Status bar", footer: Self.footer) {
                Toggle(L("แสดงอุณหภูมิจุดที่ร้อนที่สุด", "Show hottest temperature"), isOn: $settings.showTemperatureInBar).classicRow()
                ClassicDivider()
                Toggle(L("แสดง RAM ที่ใช้อยู่", "Show RAM in use"), isOn: $settings.showRAMInBar).classicRow()
                ClassicDivider()
                Toggle(L("โหมดกะทัดรัด (ซ่อนไอคอน เหลือแค่ตัวเลข)", "Compact mode (numbers only, no icon)"), isOn: $settings.compactStatusBar).classicRow()
            }
            topMemorySection
            SensorIntervalSettings(sensors: sensors)
        }
    }

    private var topMemorySection: some View {
        ClassicSection(header: "Dashboard",
                       footer: L("นับแยกทีละ process เหมือน Activity Monitor · อ่านเฉพาะตอนเปิด dashboard",
                                 "Counted per process, like Activity Monitor · only read while the dashboard is open")) {
            ClassicPickerRow(title: L("process ที่ใช้ RAM มากสุด", "Top memory processes"), selection: $settings.topMemoryCount) {
                Text(L("ไม่แสดง", "Hidden")).tag(0)
                ForEach(AppSettings.topMemoryCountChoices, id: \.self) { Text(L("\($0) อันดับ", "Top \($0)")).tag($0) }
            }
        }
    }

    private static var footer: String {
        let warm = AppConstants.warmThreshold.celsiusText(decimals: 0)
        let hot = AppConstants.hotThreshold.celsiusText(decimals: 0)
        return L("เปิดทั้งสองอย่าง = 2 บรรทัด (อุณหภูมิบน RAM ล่าง) · ปิดทั้งสองอย่าง = แสดงแค่ไอคอน\n"
                 + "โหมดกะทัดรัดช่วยประหยัดที่บน menu bar ไม่ให้ไอคอนแอปอื่นล้นเข้าไปใต้ติ่งกล้อง\n"
                 + "ตัวเลขเป็นสีส้มเมื่อถึง \(warm) · พื้นแดงและเปลวไฟเมื่อถึง \(hot)",
                 "Both on = 2 lines (temperature on top, RAM below) · both off = icon only\n"
                 + "Compact mode saves menu bar space so other icons don't hide under the camera notch\n"
                 + "Numbers turn orange at \(warm) · red background with a flame at \(hot)")
    }
}

// MARK: - Clipboard

private struct ClipboardSettingsView: View {
    @ObservedObject var clipboard: ClipboardManager
    let open: @MainActor () -> Void
    let navigate: SettingsNavigate
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .clipboard, subtitle: L("เก็บประวัติข้อความ รูป และไฟล์ที่ copy", "Keeps a history of copied text, images and files")) {
            ClassicSection(footer: L("ปิดแล้วจะหยุดเก็บประวัติ และคีย์ลัดจะใช้ไม่ได้",
                                      "Turning off stops recording history and disables the shortcut")) {
                Toggle(L("เปิดใช้ประวัติ Clipboard", "Enable clipboard history"), isOn: $settings.clipboardEnabled).classicRow()
                ClassicDivider()
                HotKeyLinkRow(action: .clipboard, navigate: navigate)
            }
            historySection
            Button(L("เปิด Clipboard ตอนนี้", "Open clipboard now")) { open() }
                .disabled(!settings.clipboardEnabled)
        }
    }

    private var historySection: some View {
        ClassicSection(header: L("ประวัติ", "History")) {
            ClassicPickerRow(title: L("จำนวนรายการสูงสุด", "Maximum items"), selection: $settings.clipboardMaxItems) {
                ForEach(AppSettings.clipboardMaxItemsChoices, id: \.self) { Text(L("\($0) รายการ", "\($0) items")).tag($0) }
            }
            ClassicDivider()
            HStack {
                Text(L("ตอนนี้มี \(clipboard.items.count) รายการ", "\(clipboard.items.count) items now"))
                Spacer()
                Button(L("ล้างประวัติ", "Clear history"), role: .destructive) { clipboard.clear() }
                    .disabled(clipboard.items.isEmpty)
            }
            .classicRow()
        }
        .disabled(!settings.clipboardEnabled)
    }
}

// MARK: - เลือกสี

private struct ColorPickerSettingsView: View {
    let context: SettingsContext
    @ObservedObject var colors: ColorPickerState
    let navigate: SettingsNavigate
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .colorPicker, subtitle: L("ดูดสีจากหน้าจอ แล้ว copy เป็น HEX / RGB / HSL", "Pick any color on screen and copy it as HEX / RGB / HSL")) {
            ClassicSection {
                Toggle(L("เปิดใช้การเลือกสี", "Enable color picker"), isOn: $settings.colorPickerEnabled).classicRow()
                ClassicDivider()
                HotKeyLinkRow(action: .colorPicker, navigate: navigate)
            }
            ClassicSection {
                HStack {
                    Button(L("เลือกสีตอนนี้", "Pick a color now")) { context.pickColor() }
                    Spacer()
                    Button(L("ล้างประวัติสี", "Clear color history") + " (\(colors.history.count))", role: .destructive) {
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
    let navigate: SettingsNavigate
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .cleaningLock, subtitle: L("ล็อกคีย์บอร์ดชั่วคราวเพื่อเช็ดทำความสะอาด", "Temporarily lock the keyboard so you can wipe it")) {
            ClassicSection {
                Toggle(L("เปิดใช้การล็อกคีย์บอร์ด", "Enable keyboard lock"), isOn: $settings.cleaningLockEnabled).classicRow()
                ClassicDivider()
                HotKeyLinkRow(action: .cleaningLock, navigate: navigate)
            }
            ClassicSection(footer: L("ปลดล็อกก่อนเวลาได้โดยเอาเมาส์กด \"เสร็จแล้ว\"", "Unlock early by clicking \"Done\" with the mouse")) {
                ClassicPickerRow(title: L("ปลดล็อกอัตโนมัติหลัง", "Unlock automatically after"), selection: $settings.cleaningLockDuration) {
                    ForEach(AppSettings.cleaningLockDurationChoices, id: \.self) {
                        Text(AppSettings.durationText($0)).tag($0)
                    }
                }
                ClassicDivider()
                HStack {
                    Spacer()
                    Button(L("เริ่มล็อกตอนนี้", "Lock now")) { context.startCleaningLock() }
                }
                .classicRow()
            }
            .disabled(!settings.cleaningLockEnabled)
        }
    }
}
