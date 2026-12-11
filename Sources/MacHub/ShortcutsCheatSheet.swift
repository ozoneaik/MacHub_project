import AppKit
import SwiftUI

// MARK: - ข้อมูล

/// คีย์ลัด 1 อัน เช่น ⌘ C = คัดลอก
struct MacShortcut: Identifiable {
    let id = UUID()
    let keys: [String]
    let title: String
    let note: String?

    /// เขียนปุ่มคั่นด้วยช่องว่าง เช่น "⇧ ⌘ 4 Space" → [⇧] [⌘] [4] [Space]
    init(_ keys: String, _ title: String, note: String? = nil) {
        self.keys = keys.split(separator: " ").map(String.init)
        self.title = title
        self.note = note
    }

    /// คีย์ลัดของ MacHub เอง (ดึงจาก HotKey → แก้คีย์ที่เดียว หน้านี้เปลี่ยนตาม)
    init(hotKey: HotKey, _ title: String) {
        keys = KeyNames.symbols(for: hotKey.modifiers) + [KeyNames.name(for: hotKey.keyCode)]  // ["⇧", "⌘", "V"]
        self.title = title
        note = nil
    }

    /// ค้นหาได้ทั้งชื่อ คำอธิบาย และตัวปุ่ม
    func matches(_ query: String) -> Bool {
        ([title, note ?? ""] + keys).contains { $0.localizedCaseInsensitiveContains(query) }
    }
}

/// หมวดคีย์ลัด เช่น "จับภาพหน้าจอ"
struct ShortcutCategory: Identifiable {
    let title: String
    let icon: String  // SF Symbol
    let color: Color
    let shortcuts: [MacShortcut]

    var id: String { title }

    /// ชื่อหมวดตรง → แสดงทั้งหมวด, ไม่งั้นแสดงเฉพาะอันที่ตรง (ไม่มีเลย = nil)
    func filtered(by query: String) -> ShortcutCategory? {
        if title.localizedCaseInsensitiveContains(query) { return self }
        let matched = shortcuts.filter { $0.matches(query) }
        guard !matched.isEmpty else { return nil }
        return ShortcutCategory(title: title, icon: icon, color: color, shortcuts: matched)
    }
}

/// รายการคีย์ลัดทั้งหมด — อยากเพิ่ม/แก้ ให้แก้ในหมวดด้านล่าง
enum ShortcutCatalog {
    /// คำนวณใหม่ทุกครั้ง → หมวด MacHub แสดงคีย์ลัดล่าสุดที่ผู้ใช้ตั้ง
    static var all: [ShortcutCategory] { [basics, screenshot, typing, windows, finder, system, machub] }
    /// ชื่อหมวดของ MacHub เอง (ตอนตรวจคีย์ซ้ำต้องข้ามหมวดนี้)
    static let machubTitle = "MacHub"

    static func filtered(by query: String) -> [ShortcutCategory] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return all }
        return all.compactMap { $0.filtered(by: trimmed) }
    }

    // แต่ละหมวดเป็น computed (static var) → เปลี่ยนภาษาแล้วข้อความเปลี่ยนตาม

    private static var basics: ShortcutCategory {
        ShortcutCategory(title: L("พื้นฐาน", "Basics"), icon: "doc.on.doc.fill", color: .blue, shortcuts: [
            MacShortcut("⌘ C", L("คัดลอก (Copy)", "Copy")),
            MacShortcut("⌘ X", L("ตัด (Cut)", "Cut")),
            MacShortcut("⌘ V", L("วาง (Paste)", "Paste")),
            MacShortcut("⌥ ⇧ ⌘ V", L("วางแบบไม่เอารูปแบบ (Paste and Match Style)", "Paste and Match Style"),
                        note: L("ได้แค่ข้อความ ไม่เอาฟอนต์/สีมาด้วย", "Text only, without fonts or colors")),
            MacShortcut("⌘ Z", L("ย้อนกลับ (Undo)", "Undo")),
            MacShortcut("⇧ ⌘ Z", L("ทำซ้ำ (Redo)", "Redo")),
            MacShortcut("⌘ A", L("เลือกทั้งหมด (Select All)", "Select All")),
            MacShortcut("⌘ F", L("ค้นหา (Find)", "Find")),
            MacShortcut("⌘ S", L("บันทึก (Save)", "Save")),
            MacShortcut("⌘ P", L("พิมพ์ (Print)", "Print")),
            MacShortcut("⌘ ,", L("เปิดการตั้งค่าของแอป (Settings)", "Open the app's Settings")),
        ])
    }

    private static var screenshot: ShortcutCategory {
        ShortcutCategory(title: L("จับภาพหน้าจอ", "Screenshots"), icon: "camera.viewfinder", color: .pink, shortcuts: [
            MacShortcut("⇧ ⌘ 3", L("จับทั้งหน้าจอ (Screenshot)", "Capture the whole screen")),
            MacShortcut("⇧ ⌘ 4", L("ลากเลือกพื้นที่", "Capture a selected area")),
            MacShortcut("⇧ ⌘ 4 Space", L("จับเฉพาะหน้าต่าง", "Capture a window"),
                        note: L("กด ⇧⌘4 ก่อน แล้วกด Space แล้วคลิกหน้าต่าง", "Press ⇧⌘4, then Space, then click a window")),
            MacShortcut("⇧ ⌘ 5", L("เครื่องมือจับภาพ / อัดวิดีโอหน้าจอ (Screen Record)", "Screenshot & screen recording tools")),
            MacShortcut("⌃ ⇧ ⌘ 4", L("ลากเลือกพื้นที่ → เก็บใน clipboard", "Capture an area to the clipboard"),
                        note: L("เติม ⌃ กับแบบไหนก็ได้ = ไม่บันทึกไฟล์ แต่ copy ไว้วางต่อ",
                                "Add ⌃ to any of these to copy instead of saving a file")),
        ])
    }

    private static var typing: ShortcutCategory {
        ShortcutCategory(title: L("Emoji & การพิมพ์", "Emoji & Typing"), icon: "face.smiling.inverse", color: .orange, shortcuts: [
            MacShortcut("⌃ ⌘ Space", L("เปิดหน้าต่าง Emoji & สัญลักษณ์", "Emoji & Symbols")),
            MacShortcut("🌐 E", L("เปิด Emoji (Mac รุ่นใหม่ที่มีปุ่ม 🌐/fn)", "Emoji (newer Macs with the 🌐/fn key)")),
            MacShortcut("⌃ Space", L("สลับภาษา ไทย/อังกฤษ", "Switch input language"),
                        note: L("หรือกด Caps Lock / 🌐 แล้วแต่ตั้งไว้", "Or Caps Lock / 🌐, depending on your settings")),
            MacShortcut("⌥ ⌫", L("ลบทีละคำ", "Delete a word")),
            MacShortcut("⌘ ⌫", L("ลบถึงต้นบรรทัด", "Delete to start of line")),
            MacShortcut("fn ⌫", L("ลบไปข้างหน้า (Forward Delete)", "Forward Delete")),
            MacShortcut("⌥ ← →", L("เลื่อน cursor ทีละคำ", "Move the cursor by word")),
            MacShortcut("⌘ ← →", L("ไปต้นบรรทัด / ท้ายบรรทัด", "Go to start / end of line")),
            MacShortcut("⌘ ↑ ↓", L("ไปต้นเอกสาร / ท้ายเอกสาร", "Go to start / end of document")),
            MacShortcut("⇧ + " + L("ปุ่มลูกศร", "Arrows"), L("เลือกข้อความ", "Select text"),
                        note: L("ใช้ร่วมกับ ⌥ หรือ ⌘ ได้ เช่น ⇧⌥← เลือกทีละคำ", "Combine with ⌥ or ⌘, e.g. ⇧⌥← selects by word")),
        ])
    }

    private static var windows: ShortcutCategory {
        ShortcutCategory(title: L("หน้าต่าง & แอป", "Windows & Apps"), icon: "macwindow", color: .purple, shortcuts: [
            MacShortcut("⌘ Tab", L("สลับแอป", "Switch apps")),
            MacShortcut("⌘ `", L("สลับหน้าต่างในแอปเดียวกัน", "Switch windows of the same app")),
            MacShortcut("⌘ N", L("หน้าต่างใหม่", "New window")),
            MacShortcut("⌘ T", L("แท็บใหม่", "New tab")),
            MacShortcut("⌘ W", L("ปิดหน้าต่าง / แท็บ", "Close window / tab")),
            MacShortcut("⌘ Q", L("ออกจากแอป (Quit)", "Quit the app")),
            MacShortcut("⌘ H", L("ซ่อนแอป (Hide)", "Hide the app")),
            MacShortcut("⌥ ⌘ H", L("ซ่อนแอปอื่นทั้งหมด", "Hide all other apps")),
            MacShortcut("⌘ M", L("ย่อหน้าต่างลง Dock (Minimize)", "Minimize to the Dock")),
            MacShortcut("⌃ ⌘ F", L("เต็มจอ (Full Screen)", "Full Screen")),
            MacShortcut("⌥ ⌘ Esc", L("บังคับปิดแอปที่ค้าง (Force Quit)", "Force Quit a frozen app")),
            MacShortcut("⌃ ↑", L("Mission Control (ดูทุกหน้าต่าง)", "Mission Control (all windows)")),
            MacShortcut("⌃ ← →", L("สลับ Desktop (Space)", "Switch Desktop (Space)")),
        ])
    }

    private static var finder: ShortcutCategory {
        ShortcutCategory(title: L("Finder & ไฟล์", "Finder & Files"), icon: "folder.fill", color: .teal, shortcuts: [
            MacShortcut("Space", L("ดูไฟล์ด่วน (Quick Look)", "Quick Look")),
            MacShortcut("⏎", L("เปลี่ยนชื่อไฟล์", "Rename")),
            MacShortcut("⌘ D", L("ทำสำเนาไฟล์ (Duplicate)", "Duplicate")),
            MacShortcut("⌥ ⌘ V", L("ย้ายไฟล์ (Move)", "Move file"),
                        note: L("กด ⌘C ที่ไฟล์ก่อน แล้ว ⌥⌘V ที่ปลายทาง", "Press ⌘C on the file, then ⌥⌘V at the destination")),
            MacShortcut("⇧ ⌘ N", L("สร้างโฟลเดอร์ใหม่", "New folder")),
            MacShortcut("⌘ I", L("ดูข้อมูลไฟล์ (Get Info)", "Get Info")),
            MacShortcut("⌘ ⌫", L("ย้ายลงถังขยะ", "Move to Trash")),
            MacShortcut("⇧ ⌘ ⌫", L("ล้างถังขยะ", "Empty Trash")),
            MacShortcut("⇧ ⌘ G", L("ไปยังโฟลเดอร์ (พิมพ์ path)", "Go to folder (type a path)")),
            MacShortcut("⇧ ⌘ .", L("แสดง / ซ่อนไฟล์ที่ซ่อนอยู่", "Show / hide hidden files")),
            MacShortcut("⌘ ↑", L("ขึ้นไปโฟลเดอร์แม่", "Go to the enclosing folder")),
        ])
    }

    private static var system: ShortcutCategory {
        ShortcutCategory(title: L("ระบบ", "System"), icon: "gearshape.fill", color: .gray, shortcuts: [
            MacShortcut("⌘ Space", L("ค้นหาด้วย Spotlight", "Spotlight search")),
            MacShortcut("⌃ ⌘ Q", L("ล็อกหน้าจอ", "Lock screen")),
            MacShortcut("⇧ ⌘ Q", L("ออกจากระบบ (Log Out)", "Log Out")),
            MacShortcut("⌥ ⇧ 🔊", L("ปรับเสียง / ความสว่างทีละนิด (¼ ขั้น)", "Adjust volume / brightness in ¼ steps")),
            MacShortcut("⌥ 🔊", L("เปิดตั้งค่าเสียง", "Open Sound settings"),
                        note: L("⌥ + ปุ่มความสว่าง = เปิดตั้งค่าจอ", "⌥ + a brightness key = Display settings")),
            MacShortcut(L("⌥ คลิก", "⌥ Click"), L("กด ⌥ ค้างแล้วคลิกไอคอน Wi-Fi / เสียง บน menu bar", "Hold ⌥ and click the Wi-Fi / Sound icon in the menu bar"),
                        note: L("ดูรายละเอียดเพิ่ม เช่น IP, ช่องสัญญาณ", "Shows extra details such as IP address and channel")),
        ])
    }

    private static var machub: ShortcutCategory {
        ShortcutCategory(title: machubTitle, icon: "sparkles", color: .indigo, shortcuts: [
            MacShortcut(hotKey: .clipboard, HotKeyAction.clipboard.title),
            MacShortcut(hotKey: .colorPicker, HotKeyAction.colorPicker.title),
            MacShortcut(hotKey: .shortcuts, L("เปิดหน้าคีย์ลัดนี้", "Open this cheat sheet")),
        ])
    }
}

// MARK: - หน้าต่าง

/// หน้าต่าง "คีย์ลัดของ Mac" (เปิดจาก ⌘⌥K หรือปุ่มใน dashboard)
@MainActor
final class ShortcutsWindowController {
    private let window = HostingWindow(
        title: L("คีย์ลัดของ Mac", "Mac Shortcuts"),
        size: CGSize(width: 560, height: 640),
        style: [.titled, .closable, .miniaturizable, .resizable],
        content: { ShortcutsView() }
    )

    func show() {
        window.show()
    }
}

// MARK: - หน้าตา (SwiftUI)

struct ShortcutsView: View {
    @State private var query = ""
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        let categories = ShortcutCatalog.filtered(by: query)

        VStack(spacing: 0) {
            // ช่องค้นหา
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(L("ค้นหา เช่น copy, จับภาพ, emoji, ⌘", "Search, e.g. copy, screenshot, emoji, ⌘"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15))
                    .focused($isSearchFocused)
            }
            .padding(14)

            Divider()

            if categories.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(categories) { ShortcutSection(category: $0) }
                    }
                    .padding(16)
                }
            }
        }
        .frame(minWidth: 460, minHeight: 400)
        .onAppear { isSearchFocused = true }
    }
}

/// หัวข้อหมวด + การ์ดรายการคีย์ลัด
private struct ShortcutSection: View {
    let category: ShortcutCategory

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(category.title, systemImage: category.icon)
                .font(.headline)
                .foregroundStyle(category.color)

            VStack(spacing: 0) {
                ForEach(category.shortcuts) { shortcut in
                    ShortcutRow(shortcut: shortcut)
                    if shortcut.id != category.shortcuts.last?.id { Divider() }
                }
            }
            .padding(.horizontal, 12)
            .cardBackground()
        }
    }
}

/// 1 แถว: ชื่อ (+ คำอธิบาย) ซ้าย, ปุ่มขวา
private struct ShortcutRow: View {
    let shortcut: MacShortcut

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(shortcut.title).font(.callout)
                if let note = shortcut.note {
                    Text(note).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 8)
            KeyCaps(keys: shortcut.keys)
        }
        .padding(.vertical, 8)
        .textSelection(.enabled)
    }
}

/// วาดปุ่มเป็นรูปปุ่มคีย์บอร์ด เช่น [⌘] [C]
private struct KeyCaps: View {
    let keys: [String]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .padding(.horizontal, 6)
                    .frame(minWidth: 24, minHeight: 22)
                    .background(.background, in: RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.tertiary))
            }
        }
        .fixedSize()
    }
}
