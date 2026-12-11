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

    private static let basics = ShortcutCategory(title: "พื้นฐาน", icon: "doc.on.doc.fill", color: .blue, shortcuts: [
        MacShortcut("⌘ C", "คัดลอก (Copy)"),
        MacShortcut("⌘ X", "ตัด (Cut)"),
        MacShortcut("⌘ V", "วาง (Paste)"),
        MacShortcut("⌥ ⇧ ⌘ V", "วางแบบไม่เอารูปแบบ (Paste and Match Style)", note: "ได้แค่ข้อความ ไม่เอาฟอนต์/สีมาด้วย"),
        MacShortcut("⌘ Z", "ย้อนกลับ (Undo)"),
        MacShortcut("⇧ ⌘ Z", "ทำซ้ำ (Redo)"),
        MacShortcut("⌘ A", "เลือกทั้งหมด (Select All)"),
        MacShortcut("⌘ F", "ค้นหา (Find)"),
        MacShortcut("⌘ S", "บันทึก (Save)"),
        MacShortcut("⌘ P", "พิมพ์ (Print)"),
        MacShortcut("⌘ ,", "เปิดการตั้งค่าของแอป (Settings)"),
    ])

    private static let screenshot = ShortcutCategory(title: "จับภาพหน้าจอ", icon: "camera.viewfinder", color: .pink, shortcuts: [
        MacShortcut("⇧ ⌘ 3", "จับทั้งหน้าจอ (Screenshot)"),
        MacShortcut("⇧ ⌘ 4", "ลากเลือกพื้นที่"),
        MacShortcut("⇧ ⌘ 4 Space", "จับเฉพาะหน้าต่าง", note: "กด ⇧⌘4 ก่อน แล้วกด Space แล้วคลิกหน้าต่าง"),
        MacShortcut("⇧ ⌘ 5", "เครื่องมือจับภาพ / อัดวิดีโอหน้าจอ (Screen Record)"),
        MacShortcut("⌃ ⇧ ⌘ 4", "ลากเลือกพื้นที่ → เก็บใน clipboard", note: "เติม ⌃ กับแบบไหนก็ได้ = ไม่บันทึกไฟล์ แต่ copy ไว้วางต่อ"),
    ])

    private static let typing = ShortcutCategory(title: "Emoji & การพิมพ์", icon: "face.smiling.inverse", color: .orange, shortcuts: [
        MacShortcut("⌃ ⌘ Space", "เปิดหน้าต่าง Emoji & สัญลักษณ์"),
        MacShortcut("🌐 E", "เปิด Emoji (Mac รุ่นใหม่ที่มีปุ่ม 🌐/fn)"),
        MacShortcut("⌃ Space", "สลับภาษา ไทย/อังกฤษ", note: "หรือกด Caps Lock / 🌐 แล้วแต่ตั้งไว้"),
        MacShortcut("⌥ ⌫", "ลบทีละคำ"),
        MacShortcut("⌘ ⌫", "ลบถึงต้นบรรทัด"),
        MacShortcut("fn ⌫", "ลบไปข้างหน้า (Forward Delete)"),
        MacShortcut("⌥ ← →", "เลื่อน cursor ทีละคำ"),
        MacShortcut("⌘ ← →", "ไปต้นบรรทัด / ท้ายบรรทัด"),
        MacShortcut("⌘ ↑ ↓", "ไปต้นเอกสาร / ท้ายเอกสาร"),
        MacShortcut("⇧ + ปุ่มลูกศร", "เลือกข้อความ", note: "ใช้ร่วมกับ ⌥ หรือ ⌘ ได้ เช่น ⇧⌥← เลือกทีละคำ"),
    ])

    private static let windows = ShortcutCategory(title: "หน้าต่าง & แอป", icon: "macwindow", color: .purple, shortcuts: [
        MacShortcut("⌘ Tab", "สลับแอป"),
        MacShortcut("⌘ `", "สลับหน้าต่างในแอปเดียวกัน"),
        MacShortcut("⌘ N", "หน้าต่างใหม่"),
        MacShortcut("⌘ T", "แท็บใหม่"),
        MacShortcut("⌘ W", "ปิดหน้าต่าง / แท็บ"),
        MacShortcut("⌘ Q", "ออกจากแอป (Quit)"),
        MacShortcut("⌘ H", "ซ่อนแอป (Hide)"),
        MacShortcut("⌥ ⌘ H", "ซ่อนแอปอื่นทั้งหมด"),
        MacShortcut("⌘ M", "ย่อหน้าต่างลง Dock (Minimize)"),
        MacShortcut("⌃ ⌘ F", "เต็มจอ (Full Screen)"),
        MacShortcut("⌥ ⌘ Esc", "บังคับปิดแอปที่ค้าง (Force Quit)"),
        MacShortcut("⌃ ↑", "Mission Control (ดูทุกหน้าต่าง)"),
        MacShortcut("⌃ ← →", "สลับ Desktop (Space)"),
    ])

    private static let finder = ShortcutCategory(title: "Finder & ไฟล์", icon: "folder.fill", color: .teal, shortcuts: [
        MacShortcut("Space", "ดูไฟล์ด่วน (Quick Look)"),
        MacShortcut("⏎", "เปลี่ยนชื่อไฟล์"),
        MacShortcut("⌘ D", "ทำสำเนาไฟล์ (Duplicate)"),
        MacShortcut("⌥ ⌘ V", "ย้ายไฟล์ (Move)", note: "กด ⌘C ที่ไฟล์ก่อน แล้ว ⌥⌘V ที่ปลายทาง"),
        MacShortcut("⇧ ⌘ N", "สร้างโฟลเดอร์ใหม่"),
        MacShortcut("⌘ I", "ดูข้อมูลไฟล์ (Get Info)"),
        MacShortcut("⌘ ⌫", "ย้ายลงถังขยะ"),
        MacShortcut("⇧ ⌘ ⌫", "ล้างถังขยะ"),
        MacShortcut("⇧ ⌘ G", "ไปยังโฟลเดอร์ (พิมพ์ path)"),
        MacShortcut("⇧ ⌘ .", "แสดง / ซ่อนไฟล์ที่ซ่อนอยู่"),
        MacShortcut("⌘ ↑", "ขึ้นไปโฟลเดอร์แม่"),
    ])

    private static let system = ShortcutCategory(title: "ระบบ", icon: "gearshape.fill", color: .gray, shortcuts: [
        MacShortcut("⌘ Space", "ค้นหาด้วย Spotlight"),
        MacShortcut("⌃ ⌘ Q", "ล็อกหน้าจอ"),
        MacShortcut("⇧ ⌘ Q", "ออกจากระบบ (Log Out)"),
        MacShortcut("⌥ ⇧ 🔊", "ปรับเสียง / ความสว่างทีละนิด (¼ ขั้น)"),
        MacShortcut("⌥ 🔊", "เปิดตั้งค่าเสียง", note: "⌥ + ปุ่มความสว่าง = เปิดตั้งค่าจอ"),
        MacShortcut("⌥ คลิก", "กด ⌥ ค้างแล้วคลิกไอคอน Wi-Fi / เสียง บน menu bar", note: "ดูรายละเอียดเพิ่ม เช่น IP, ช่องสัญญาณ"),
    ])

    private static var machub: ShortcutCategory {
        ShortcutCategory(title: machubTitle, icon: "sparkles", color: .indigo, shortcuts: [
            MacShortcut(hotKey: .clipboard, "เปิดประวัติ Clipboard"),
            MacShortcut(hotKey: .colorPicker, "เลือกสีจากหน้าจอ"),
            MacShortcut(hotKey: .shortcuts, "เปิดหน้าคีย์ลัดนี้"),
        ])
    }
}

// MARK: - หน้าต่าง

/// หน้าต่าง "คีย์ลัดของ Mac" (เปิดจาก ⌘⌥K หรือปุ่มใน dashboard)
@MainActor
final class ShortcutsWindowController {
    private let window = HostingWindow(
        title: "คีย์ลัดของ Mac",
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
                TextField("ค้นหา เช่น copy, จับภาพ, emoji, ⌘", text: $query)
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
