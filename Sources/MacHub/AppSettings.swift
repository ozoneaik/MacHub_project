import Foundation

/// ค่าตั้งของแอปทั้งหมด (เก็บใน UserDefaults) — แก้ได้จากหน้า "ตั้งค่า" เท่านั้น
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    /// ชื่อ key ใน UserDefaults (พิมพ์ผิดแล้วคอมไพล์ไม่ผ่าน)
    enum Key: String {
        case showTemperatureInBar, showRAMInBar, compactStatusBar
        /// ชื่อ key เดิมตั้งแต่สมัยที่ยังเป็นเมนู → ค่าที่ผู้ใช้ตั้งไว้ยังใช้ได้
        case showBatteryInDashboard = "showBatteryInMenu"
        case clipboardEnabled, clipboardMaxItems
        case colorPickerEnabled, colorHistory
        case cleaningLockEnabled, cleaningLockDuration
        case sensorIntervals
        case appLanguage
        /// MacHub รุ่นเก่าเก็บ % จำกัดการชาร์จไว้ที่นี่ (ย้ายไปตัวช่วยแล้ว)
        case legacyChargeLimit = "chargeLimit"
    }

    // อุณหภูมิ / RAM บน status bar
    @Published var showTemperatureInBar: Bool { didSet { save(showTemperatureInBar, .showTemperatureInBar) } }
    @Published var showRAMInBar: Bool { didSet { save(showRAMInBar, .showRAMInBar) } }
    /// ซ่อนไอคอน เหลือแค่ตัวเลข (ประหยัดที่บน menu bar)
    @Published var compactStatusBar: Bool { didSet { save(compactStatusBar, .compactStatusBar) } }

    // แบต
    @Published var showBatteryInDashboard: Bool { didSet { save(showBatteryInDashboard, .showBatteryInDashboard) } }

    // Clipboard
    @Published var clipboardEnabled: Bool { didSet { save(clipboardEnabled, .clipboardEnabled) } }
    @Published var clipboardMaxItems: Int { didSet { save(clipboardMaxItems, .clipboardMaxItems) } }

    // เลือกสี
    @Published var colorPickerEnabled: Bool { didSet { save(colorPickerEnabled, .colorPickerEnabled) } }

    // ล็อกคีย์บอร์ด (วินาที)
    @Published var cleaningLockEnabled: Bool { didSet { save(cleaningLockEnabled, .cleaningLockEnabled) } }
    @Published var cleaningLockDuration: Int { didSet { save(cleaningLockDuration, .cleaningLockDuration) } }

    /// ภาษาของแอป (ตามระบบ / ไทย / English)
    @Published var language: AppLanguage { didSet { save(language.rawValue, .appLanguage) } }

    /// คีย์ลัดที่ผู้ใช้ตั้งเอง [ฟีเจอร์: [keyCode, modifiers]] — ไม่มีในนี้ = ใช้ค่าเริ่มต้น
    @Published private(set) var customHotKeys: [String: [Int]] {
        didSet { UserDefaults.standard.set(customHotKeys, forKey: HotKeyAction.storageKey) }
    }

    // รอบการอ่านค่าของแต่ละเซ็นเซอร์
    @Published var sensorIntervals: SensorIntervals { didSet { save(sensorIntervals.custom, .sensorIntervals) } }

    static let clipboardMaxItemsChoices = [20, 50, 100, 200]
    static let cleaningLockDurationChoices = [60, 120, 180, 300]

    private init() {
        showTemperatureInBar = Self.load(.showTemperatureInBar, true)
        showRAMInBar = Self.load(.showRAMInBar, true)
        compactStatusBar = Self.load(.compactStatusBar, false)
        showBatteryInDashboard = Self.load(.showBatteryInDashboard, true)
        clipboardEnabled = Self.load(.clipboardEnabled, true)
        clipboardMaxItems = Self.load(.clipboardMaxItems, 50)
        colorPickerEnabled = Self.load(.colorPickerEnabled, true)
        cleaningLockEnabled = Self.load(.cleaningLockEnabled, true)
        cleaningLockDuration = Self.load(.cleaningLockDuration, 120)
        language = AppLanguage.selected
        customHotKeys = UserDefaults.standard.dictionary(forKey: HotKeyAction.storageKey) as? [String: [Int]] ?? [:]
        sensorIntervals = SensorIntervals(custom: Self.load(.sensorIntervals, [String: Int]()))
    }

    private static func load<T>(_ key: Key, _ fallback: T) -> T {
        UserDefaults.standard.object(forKey: key.rawValue) as? T ?? fallback
    }

    private func save<T>(_ value: T, _ key: Key) {
        UserDefaults.standard.set(value, forKey: key.rawValue)
    }

    /// ฟีเจอร์นี้เปิดใช้อยู่ไหม (หมวดที่ปิดไม่ได้ = เปิดเสมอ) — ใช้ทั้งคีย์ลัด ปุ่มลัด และ action
    func isEnabled(_ section: SettingsSection) -> Bool {
        switch section {
        case .clipboard: clipboardEnabled
        case .colorPicker: colorPickerEnabled
        case .cleaningLock: cleaningLockEnabled
        case .general, .temperature, .battery: true
        }
    }

    /// ตั้งคีย์ลัดใหม่ (ตั้งเท่าค่าเริ่มต้น = ลบออก ไม่ต้องเก็บ)
    func setHotKey(_ key: HotKey, for action: HotKeyAction) {
        customHotKeys[action.rawValue] = key == action.defaultKey
            ? nil
            : [Int(key.keyCode), Int(key.modifiers.rawValue)]
    }

    func resetHotKey(for action: HotKeyAction) {
        customHotKeys[action.rawValue] = nil
    }

    /// เช่น 120 → "2 นาที" / "2 min"
    static func durationText(_ seconds: Int) -> String {
        L("\(seconds / 60) นาที", "\(seconds / 60) min")
    }
}
