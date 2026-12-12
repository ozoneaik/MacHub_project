import CoreGraphics
import Foundation

// MARK: - คีย์ลัด

/// คีย์ลัด 1 ชุด = ปุ่มหลัก + ปุ่มเสริม — ใช้ทั้งตอนดักคีย์และตอนแสดงข้อความ
struct HotKey: Equatable {
    let keyCode: CGKeyCode
    let modifiers: CGEventFlags

    /// ปุ่มเสริมที่สนใจ (ไม่นับ Caps Lock, fn ฯลฯ)
    static let relevantModifiers: CGEventFlags = [.maskCommand, .maskShift, .maskAlternate, .maskControl]

    init(keyCode: CGKeyCode, modifiers: CGEventFlags) {
        self.keyCode = keyCode
        self.modifiers = modifiers.intersection(Self.relevantModifiers)
    }

    /// เช่น "⇧⌘V" (เรียงปุ่มเสริมแบบเมนูของ macOS: ⌃ ⌥ ⇧ ⌘)
    var display: String { (KeyNames.symbols(for: modifiers) + [KeyNames.name(for: keyCode)]).joined() }

    /// ต้องกดปุ่มเสริมตรงตามที่กำหนดพอดี (ไม่มีปุ่มเสริมอื่นเกิน)
    func matches(_ keyCode: CGKeyCode, _ flags: CGEventFlags) -> Bool {
        keyCode == self.keyCode && flags.intersection(Self.relevantModifiers) == modifiers
    }

    /// ใช้เป็นคีย์ลัดทั้งระบบได้ไหม: ต้องมี ⌘ ⌃ หรือ ⌥ อย่างน้อยหนึ่งตัว (F1–F12 กดเดี่ยวได้)
    /// ไม่งั้นพิมพ์ตัวอักษรธรรมดาไม่ได้ เช่น ตั้ง ⇧A แล้วจะพิมพ์ตัว A ใหญ่ไม่ได้อีกเลย
    var isUsable: Bool {
        !modifiers.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty
            || KeyNames.isFunctionKey(keyCode)
    }
}

/// ฟีเจอร์ของ MacHub ที่มีคีย์ลัด
enum HotKeyAction: String, CaseIterable, Identifiable {
    case clipboard, colorPicker, cleaner, cleaningLock, shortcuts

    /// ชื่อ key ใน UserDefaults: [ชื่อฟีเจอร์: [keyCode, modifiers]] ([] = ผู้ใช้เอาคีย์ออก)
    static let storageKey = "customHotKeys"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clipboard: L("เปิดประวัติ Clipboard", "Open clipboard history")
        case .colorPicker: L("เลือกสีจากหน้าจอ", "Pick a color from screen")
        case .cleaner: L("เปิดล้างเครื่อง", "Open Clean My Mac")
        case .cleaningLock: L("เริ่มล็อกคีย์บอร์ด", "Start keyboard lock")
        case .shortcuts: L("ดูคีย์ลัดของ Mac", "Show Mac shortcuts")
        }
    }

    /// หมวดในหน้าตั้งค่าของฟีเจอร์นี้ (ใช้ไอคอน/สีเดียวกัน)
    var section: SettingsSection {
        switch self {
        case .clipboard: .clipboard
        case .colorPicker: .colorPicker
        case .cleaner: .cleaner
        case .cleaningLock: .cleaningLock
        case .shortcuts: .macShortcuts
        }
    }

    /// คีย์เริ่มต้น (nil = ฟีเจอร์นี้ไม่มีคีย์จนกว่าผู้ใช้จะตั้งเอง)
    var defaultKey: HotKey? {
        switch self {
        case .clipboard: HotKey(keyCode: KeyCode.v, modifiers: [.maskCommand, .maskShift])
        case .colorPicker: HotKey(keyCode: KeyCode.c, modifiers: [.maskCommand, .maskAlternate])
        case .shortcuts: HotKey(keyCode: KeyCode.k, modifiers: [.maskCommand, .maskAlternate])
        case .cleaner, .cleaningLock: nil
        }
    }

    /// คีย์ลัดที่ใช้อยู่ (nil = ไม่มี) — อ่านตรงจาก UserDefaults (เรียกได้ทุกที่) / เขียนผ่าน AppSettings.setHotKey เท่านั้น
    var current: HotKey? {
        let saved = UserDefaults.standard.dictionary(forKey: Self.storageKey) as? [String: [Int]]
        guard let pair = saved?[rawValue] else { return defaultKey }
        guard pair.count == 2 else { return nil }  // [] = ผู้ใช้เอาคีย์ออก
        return HotKey(keyCode: CGKeyCode(pair[0]), modifiers: CGEventFlags(rawValue: UInt64(pair[1])))
    }

    /// เช่น "⇧⌘V" หรือ "ยังไม่ได้ตั้ง"
    var displayText: String {
        current?.display ?? L("ยังไม่ได้ตั้ง", "Not set")
    }

    var isCustomized: Bool { current != defaultKey }
}

// MARK: - ชื่อปุ่ม

/// ชื่อปุ่มสำหรับแสดงผล — ตามตำแหน่งปุ่มของคีย์บอร์ด US (ไม่ขึ้นกับภาษาที่พิมพ์อยู่ ไทยหรืออังกฤษก็เหมือนกัน)
enum KeyNames {
    private static let names: [CGKeyCode: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 31: "O", 32: "U",
        34: "I", 35: "P", 37: "L", 38: "J", 40: "K", 45: "N", 46: "M",
        18: "1", 19: "2", 20: "3", 21: "4", 23: "5", 22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
        24: "=", 27: "-", 30: "]", 33: "[", 39: "'", 41: ";", 42: "\\", 43: ",", 44: "/", 47: ".", 50: "`",
        36: "⏎", 48: "⇥", 49: "Space", 51: "⌫", 53: "Esc", 117: "⌦",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
    ]
    private static let codes = Dictionary(names.map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
    private static let functionKeys: Set<CGKeyCode> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
    private static let modifierSymbols: [(symbol: String, flag: CGEventFlags)] = [
        ("⌃", .maskControl), ("⌥", .maskAlternate), ("⇧", .maskShift), ("⌘", .maskCommand),
    ]

    static func name(for keyCode: CGKeyCode) -> String {
        names[keyCode] ?? "Key \(keyCode)"
    }

    /// ย้อนกลับ ชื่อ → keyCode (ใช้อ่านคีย์ลัดจากเมนูแอปอื่น และรายการคีย์ลัดของ Mac)
    static func keyCode(for name: String) -> CGKeyCode? {
        codes[name.uppercased()]
    }

    /// สัญลักษณ์ปุ่มเสริมตามลำดับมาตรฐาน เช่น [.maskCommand, .maskShift] → ["⇧", "⌘"]
    static func symbols(for modifiers: CGEventFlags) -> [String] {
        modifierSymbols.filter { modifiers.contains($0.flag) }.map(\.symbol)
    }

    /// "⌘" → .maskCommand (ไม่ใช่ปุ่มเสริม = nil)
    static func modifier(for symbol: String) -> CGEventFlags? {
        modifierSymbols.first { $0.symbol == symbol }?.flag
    }

    static func isFunctionKey(_ keyCode: CGKeyCode) -> Bool {
        functionKeys.contains(keyCode)
    }
}
