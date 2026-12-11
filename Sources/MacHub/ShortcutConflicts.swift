import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// คีย์ลัดไปซ้ำกับอะไร 1 จุด
struct ShortcutConflict {
    /// ซ้ำกับส่วนไหน เช่น "ระบบ", "แอป Safari", "MacHub"
    let source: String
    /// ซ้ำกับคำสั่งอะไร เช่น "เมนู File › New Window"
    let detail: String
    /// ซ้ำกับปุ่มลัดอื่นของ MacHub เอง → ถ้ายืนยัน จะสลับคีย์กัน
    var swapWith: HotKeyAction?

    var line: String { "\(source): \(detail)" }
}

/// ตรวจว่าคีย์ลัดซ้ำกับใครบ้าง 4 แหล่ง:
/// 1) ปุ่มลัดอื่นของ MacHub  2) คีย์ลัดของระบบ (System Settings + คีย์มาตรฐานของ Mac)
/// 3) เมนูของแอปที่เปิดอยู่  4) คีย์ลัดทั้งระบบที่แอปอื่นจองไว้ (เช่น Raycast, Alfred)
@MainActor
enum ShortcutConflictChecker {
    static func check(_ key: HotKey, for action: HotKeyAction) async -> [ShortcutConflict] {
        var result = machubConflicts(key, excluding: action)
        result += SystemShortcuts.conflicts(with: key)
        if GlobalHotKeyProbe.isTaken(key) {
            result.append(ShortcutConflict(source: "แอปอื่น",
                                           detail: "มีแอปจองคีย์ลัดนี้ไว้ทั้งระบบ (ระบุชื่อแอปไม่ได้)"))
        }
        // ไล่เมนูของทุกแอปใช้เวลาหลายร้อย ms → ทำบน background ไม่ให้หน้าจอค้าง
        let apps = runningApps()
        result += await Task.detached(priority: .userInitiated) {
            apps.flatMap { app in
                MenuShortcutReader(pid: app.pid).menuPaths(matching: key)
                    .map { ShortcutConflict(source: "แอป \(app.name)", detail: "เมนู \($0)") }
            }
        }.value
        return result
    }

    private static func machubConflicts(_ key: HotKey, excluding action: HotKeyAction) -> [ShortcutConflict] {
        HotKeyAction.allCases
            .filter { $0 != action && $0.current == key }
            .map { ShortcutConflict(source: "MacHub", detail: $0.title, swapWith: $0) }
    }

    /// แอปที่มีหน้าต่าง/เมนู (ไม่นับ MacHub เองและโปรแกรมเบื้องหลัง)
    private static func runningApps() -> [(name: String, pid: pid_t)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .map { ($0.localizedName ?? "ไม่ทราบชื่อ", $0.processIdentifier) }
    }
}

// MARK: - คีย์ลัดของระบบ

/// คีย์ลัดของระบบ: ค่าที่ตั้งใน System Settings › Keyboard Shortcuts + รายการคีย์มาตรฐานของ Mac ในหน้าคีย์ลัด
enum SystemShortcuts {
    static func conflicts(with key: HotKey) -> [ShortcutConflict] {
        symbolicHotKeyConflicts(key) + catalogConflicts(key)
    }

    /// อ่านจาก com.apple.symbolichotkeys — ที่เดียวกับที่ System Settings เก็บ
    /// รูปแบบ: id → { enabled, value: { parameters: [ตัวอักษร, keyCode, modifiers] } }
    private static func symbolicHotKeyConflicts(_ key: HotKey) -> [ShortcutConflict] {
        let raw = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString)
        guard let entries = raw as? [String: [String: Any]] else { return [] }
        return entries.compactMap { id, entry in
            guard (entry["enabled"] as? Bool) == true,
                  let value = entry["value"] as? [String: Any],
                  let parameters = value["parameters"] as? [Int], parameters.count == 3,
                  HotKey(keyCode: CGKeyCode(clamping: parameters[1]),
                         modifiers: CGEventFlags(rawValue: UInt64(parameters[2]))) == key
            else { return nil }
            return ShortcutConflict(source: "ระบบ", detail: SystemHotKeyNames.name(for: Int(id) ?? -1))
        }
    }

    /// คีย์มาตรฐานของ Mac (⌘C, ⌘Q, ⇧⌘3 …) จากหน้า "คีย์ลัดของ Mac" — ข้ามหมวด MacHub
    private static func catalogConflicts(_ key: HotKey) -> [ShortcutConflict] {
        ShortcutCatalog.all
            .filter { $0.title != ShortcutCatalog.machubTitle }
            .flatMap { category in
                category.shortcuts
                    .filter { $0.hotKey == key }
                    .map { ShortcutConflict(source: "คีย์มาตรฐานของ Mac (\(category.title))", detail: $0.title) }
            }
    }
}

extension MacShortcut {
    /// แปลงเป็น HotKey — ได้เฉพาะแบบ "ปุ่มเสริม + ปุ่มเดียว" เช่น ⇧ ⌘ 3
    /// แบบอื่น (fn, 🌐, คลิก, ⌘ ← →) คืน nil
    var hotKey: HotKey? {
        var modifiers: CGEventFlags = []
        var mainKeys: [CGKeyCode] = []
        for key in keys {
            if let flag = KeyNames.modifier(for: key) {
                modifiers.insert(flag)
            } else if let code = KeyNames.keyCode(for: key) {
                mainKeys.append(code)
            } else {
                return nil
            }
        }
        return mainKeys.count == 1 ? HotKey(keyCode: mainKeys[0], modifiers: modifiers) : nil
    }
}

/// ชื่อของคีย์ลัดระบบตาม id ใน com.apple.symbolichotkeys (Apple ไม่ได้เปิดเผย ใช้รายการที่รู้กัน)
enum SystemHotKeyNames {
    private static let names: [Int: String] = [
        7: "ย้ายโฟกัสไปที่ menu bar", 8: "ย้ายโฟกัสไปที่ Dock", 9: "ย้ายโฟกัสไปหน้าต่างที่ใช้อยู่",
        10: "ย้ายโฟกัสไปที่ toolbar", 11: "ย้ายโฟกัสไปหน้าต่างลอย", 13: "เปลี่ยนวิธีย้ายโฟกัสด้วย Tab",
        27: "สลับหน้าต่างถัดไป", 28: "จับภาพหน้าจอ บันทึกเป็นไฟล์", 29: "จับภาพหน้าจอ เก็บใน clipboard",
        30: "จับภาพพื้นที่ที่เลือก บันทึกเป็นไฟล์", 31: "จับภาพพื้นที่ที่เลือก เก็บใน clipboard",
        32: "Mission Control", 33: "หน้าต่างของแอป (App Exposé)", 36: "แสดงเดสก์ท็อป",
        52: "เปิด/ปิดการซ่อน Dock", 57: "ย้ายโฟกัสไปที่ status menu",
        60: "เลือกภาษาก่อนหน้า", 61: "เลือกภาษาถัดไป", 64: "ค้นหาด้วย Spotlight", 65: "หน้าต่างค้นหาของ Finder",
        79: "เลื่อนไป Space ทางซ้าย", 81: "เลื่อนไป Space ทางขวา", 118: "ไปที่ Desktop 1", 119: "ไปที่ Desktop 2",
        120: "ไปที่ Desktop 3", 121: "ไปที่ Desktop 4", 160: "Launchpad", 184: "ตัวเลือกจับภาพ / อัดหน้าจอ",
    ]

    static func name(for id: Int) -> String {
        names[id] ?? "คีย์ลัดของระบบ (หมายเลข \(id)) ใน System Settings › Keyboard › Keyboard Shortcuts"
    }
}

// MARK: - คีย์ลัดทั้งระบบของแอปอื่น

/// ลองจองคีย์ลัดแบบ "ห้ามซ้ำ" (exclusive) ดู ถ้าจองไม่ได้ = มีแอปอื่นจองไว้แล้ว แล้วปล่อยคืนทันที
/// MacHub ดักคีย์ด้วย event tap ไม่ได้จองแบบนี้ → ไม่ชนกับตัวเอง
@MainActor
enum GlobalHotKeyProbe {
    static func isTaken(_ key: HotKey) -> Bool {
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x4D48_4B54), id: 1)  // "MHKT"
        let status = RegisterEventHotKey(UInt32(key.keyCode), carbonModifiers(key.modifiers), id,
                                         GetEventDispatcherTarget(), OptionBits(kEventHotKeyExclusive), &ref)
        if let ref { UnregisterEventHotKey(ref) }
        return status == OSStatus(eventHotKeyExistsErr)
    }

    /// CGEventFlags → รูปแบบปุ่มเสริมของ Carbon
    private static func carbonModifiers(_ flags: CGEventFlags) -> UInt32 {
        var result = 0
        if flags.contains(.maskCommand) { result |= cmdKey }
        if flags.contains(.maskShift) { result |= shiftKey }
        if flags.contains(.maskAlternate) { result |= optionKey }
        if flags.contains(.maskControl) { result |= controlKey }
        return UInt32(result)
    }
}

// MARK: - เมนูของแอปอื่น

/// อ่านคีย์ลัดในเมนูของแอปหนึ่งผ่าน Accessibility API (ต้องได้สิทธิ์ Accessibility ซึ่ง MacHub ขออยู่แล้ว)
struct MenuShortcutReader {
    let pid: pid_t
    /// menu bar › File › (เมนู) › New › (เมนูย่อย) › … ลึกพอสำหรับเมนูย่อย 2 ชั้น
    private static let maxDepth = 7

    /// path ของเมนูที่ใช้คีย์ลัดนี้ เช่น ["File › New Window"]
    func menuPaths(matching key: HotKey) -> [String] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)  // แอปที่ค้างอยู่จะได้ไม่ทำให้รอนาน
        guard let menuBar: AXUIElement = attribute(app, kAXMenuBarAttribute) else { return [] }
        return search(menuBar, path: [], key: key, depth: 0)
    }

    private func search(_ element: AXUIElement, path: [String], key: HotKey, depth: Int) -> [String] {
        guard depth < Self.maxDepth else { return [] }
        let children: [AXUIElement] = attribute(element, kAXChildrenAttribute) ?? []
        return children.flatMap { child -> [String] in
            let title: String = attribute(child, kAXTitleAttribute) ?? ""
            let childPath = title.isEmpty ? path : path + [title]
            let here = shortcut(of: child) == key ? [childPath.joined(separator: " › ")] : []
            return here + search(child, path: childPath, key: key, depth: depth + 1)
        }
    }

    /// คีย์ลัดของเมนู 1 อัน (ไม่มี = nil)
    private func shortcut(of item: AXUIElement) -> HotKey? {
        let keyCode: CGKeyCode?
        if let char: String = attribute(item, kAXMenuItemCmdCharAttribute), !char.isEmpty {
            keyCode = KeyNames.keyCode(for: char)
        } else if let virtualKey: Int = attribute(item, kAXMenuItemCmdVirtualKeyAttribute) {
            keyCode = CGKeyCode(clamping: virtualKey)
        } else {
            keyCode = nil
        }
        guard let keyCode else { return nil }
        let modifiers: Int = attribute(item, kAXMenuItemCmdModifiersAttribute) ?? 0
        return HotKey(keyCode: keyCode, modifiers: Self.flags(fromAX: modifiers))
    }

    /// ปุ่มเสริมแบบ AX: 0 = ⌘ อย่างเดียว · +1 ⇧ · +2 ⌥ · +4 ⌃ · +8 = ไม่มี ⌘
    private static func flags(fromAX value: Int) -> CGEventFlags {
        var flags: CGEventFlags = []
        if value & 1 != 0 { flags.insert(.maskShift) }
        if value & 2 != 0 { flags.insert(.maskAlternate) }
        if value & 4 != 0 { flags.insert(.maskControl) }
        if value & 8 == 0 { flags.insert(.maskCommand) }
        return flags
    }

    private func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }
}
