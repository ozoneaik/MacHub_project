import Foundation

/// ค่าตั้งของแอปทั้งหมด (เก็บใน UserDefaults) — แก้ได้จากหน้า "ตั้งค่า" เท่านั้น
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    /// ชื่อ key ใน UserDefaults (พิมพ์ผิดแล้วคอมไพล์ไม่ผ่าน)
    enum Key: String {
        case showTemperatureInBar, showRAMInBar, showBatteryInMenu
        case clipboardEnabled, clipboardMaxItems
        case colorPickerEnabled, colorHistory
        case cleaningLockEnabled, cleaningLockDuration
        /// MacHub รุ่นเก่าเก็บ % จำกัดการชาร์จไว้ที่นี่ (ย้ายไปตัวช่วยแล้ว)
        case legacyChargeLimit = "chargeLimit"
    }

    // อุณหภูมิ / RAM บน status bar
    @Published var showTemperatureInBar: Bool { didSet { save(showTemperatureInBar, .showTemperatureInBar) } }
    @Published var showRAMInBar: Bool { didSet { save(showRAMInBar, .showRAMInBar) } }

    // แบต
    @Published var showBatteryInMenu: Bool { didSet { save(showBatteryInMenu, .showBatteryInMenu) } }

    // Clipboard
    @Published var clipboardEnabled: Bool { didSet { save(clipboardEnabled, .clipboardEnabled) } }
    @Published var clipboardMaxItems: Int { didSet { save(clipboardMaxItems, .clipboardMaxItems) } }

    // เลือกสี
    @Published var colorPickerEnabled: Bool { didSet { save(colorPickerEnabled, .colorPickerEnabled) } }

    // ล็อกคีย์บอร์ด (วินาที)
    @Published var cleaningLockEnabled: Bool { didSet { save(cleaningLockEnabled, .cleaningLockEnabled) } }
    @Published var cleaningLockDuration: Int { didSet { save(cleaningLockDuration, .cleaningLockDuration) } }

    static let clipboardMaxItemsChoices = [20, 50, 100, 200]
    static let cleaningLockDurationChoices = [60, 120, 180, 300]

    private init() {
        showTemperatureInBar = Self.load(.showTemperatureInBar, true)
        showRAMInBar = Self.load(.showRAMInBar, true)
        showBatteryInMenu = Self.load(.showBatteryInMenu, true)
        clipboardEnabled = Self.load(.clipboardEnabled, true)
        clipboardMaxItems = Self.load(.clipboardMaxItems, 50)
        colorPickerEnabled = Self.load(.colorPickerEnabled, true)
        cleaningLockEnabled = Self.load(.cleaningLockEnabled, true)
        cleaningLockDuration = Self.load(.cleaningLockDuration, 120)
    }

    private static func load<T>(_ key: Key, _ fallback: T) -> T {
        UserDefaults.standard.object(forKey: key.rawValue) as? T ?? fallback
    }

    private func save<T>(_ value: T, _ key: Key) {
        UserDefaults.standard.set(value, forKey: key.rawValue)
    }

    /// เช่น 120 → "2 นาที"
    static func durationText(_ seconds: Int) -> String {
        "\(seconds / 60) นาที"
    }
}
