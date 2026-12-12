import AppKit
import SwiftUI

/// กล่อง "ปุ่มลัด" ในหน้าตั้งค่า › ทั่วไป
/// กดปุ่มทางขวา → กดคีย์ลัดใหม่ → ตรวจว่าซ้ำไหม → ซ้ำ = ถามยืนยันก่อน / ไม่ซ้ำ = ใช้เลย
@MainActor
struct HotKeySettingsSection: View {
    @ObservedObject var keyboard: KeyboardInterceptor
    @ObservedObject private var settings = AppSettings.shared
    /// ฟีเจอร์ที่กำลังรอผู้ใช้กดคีย์
    @State private var recording: HotKeyAction?
    /// ฟีเจอร์ที่กำลังตรวจคีย์ซ้ำ
    @State private var checking: HotKeyAction?
    /// คีย์ที่ผู้ใช้ยืนยันใช้ทั้งที่ซ้ำ → แสดงว่าซ้ำกับอะไรไว้ใต้ชื่อ
    @State private var notes: [HotKeyAction: String] = [:]

    var body: some View {
        ClassicSection(header: L("คีย์ลัดของ MacHub", "MacHub shortcuts"), footer: footer) {
            ForEach(Array(HotKeyAction.allCases.enumerated()), id: \.element) { index, action in
                if index > 0 { ClassicDivider() }
                HotKeyRow(action: action, state: state(of: action), note: notes[action],
                          record: { startRecording(action) },
                          reset: { reset(action) })
            }
        }
        .disabled(!keyboard.isRunning)
        .onDisappear(perform: stopRecording)
    }

    private var footer: String {
        keyboard.isRunning
            ? L("กดปุ่มทางขวาแล้วกดคีย์ลัดใหม่ (ต้องมี ⌘ ⌃ หรือ ⌥) · esc = ยกเลิก",
                "Click the button, then press the new shortcut (needs ⌘ ⌃ or ⌥) · esc = cancel")
            : L("ต้องได้สิทธิ์ Accessibility ก่อนถึงจะตั้งคีย์ลัดได้", "Accessibility permission is needed to set shortcuts")
    }

    private func state(of action: HotKeyAction) -> HotKeyRow.State {
        if recording == action { return .recording }
        if checking == action { return .checking }
        return .idle(action.current)
    }

    // MARK: - ขั้นตอน

    private func startRecording(_ action: HotKeyAction) {
        recording = action
        keyboard.recorder = { keyCode, flags in received(keyCode, flags, for: action) }
    }

    private func stopRecording() {
        recording = nil
        keyboard.recorder = nil
    }

    /// ได้ปุ่มที่ผู้ใช้กดมาแล้ว
    private func received(_ keyCode: CGKeyCode, _ flags: CGEventFlags, for action: HotKeyAction) {
        let key = HotKey(keyCode: keyCode, modifiers: flags)
        if keyCode == KeyCode.escape && key.modifiers.isEmpty { return stopRecording() }
        guard key.isUsable else { return NSSound.beep() }  // ยังไม่มีปุ่มเสริม → รอกดใหม่
        stopRecording()
        guard key != action.current else { return }
        checking = action
        Task { @MainActor in
            let conflicts = await ShortcutConflictChecker.check(key, for: action)
            checking = nil
            apply(key, to: action, conflicts: conflicts)
        }
    }

    /// ไม่ซ้ำ = ตั้งเลย / ซ้ำ = ถามก่อน (ซ้ำกับปุ่มลัดอื่นของ MacHub → สลับคีย์กัน)
    private func apply(_ key: HotKey, to action: HotKeyAction, conflicts: [ShortcutConflict]) {
        guard conflicts.isEmpty || ConflictAlert.confirm(key: key, for: action, conflicts: conflicts) else { return }
        let previous = action.current
        for other in conflicts.compactMap(\.swapWith) {
            settings.setHotKey(previous, for: other)
            notes[other] = nil
        }
        settings.setHotKey(key, for: action)
        let outside = conflicts.filter { $0.swapWith == nil }
        notes[action] = outside.isEmpty ? nil : L("ซ้ำกับ ", "Conflicts with ") + outside.map(\.line).joined(separator: " · ")
    }

    private func reset(_ action: HotKeyAction) {
        settings.resetHotKey(for: action)
        notes[action] = nil
    }
}

/// แถว: ชื่อฟีเจอร์ (+ ซ้ำกับอะไร) ........ [↺] [ปุ่มคีย์ลัด]
private struct HotKeyRow: View {
    enum State: Equatable {
        case idle(HotKey?), recording, checking
    }

    let action: HotKeyAction
    let state: State
    let note: String?
    let record: () -> Void
    let reset: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            ClassicIcon(symbol: action.section.icon, color: action.section.color, size: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(action.title)
                if let note {
                    Text(note)
                        .font(Classic.font(11))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if showsReset {
                Button(action: reset) { Image(systemName: "arrow.counterclockwise") }
                    .help(action.defaultKey.map { L("กลับไปใช้", "Reset to") + " " + $0.display }
                          ?? L("เอาคีย์ลัดออก", "Remove shortcut"))
                    .accessibilityLabel(L("คืนค่าเริ่มต้น", "Reset to default"))
            }
            Button(action: record) { label.frame(minWidth: 110) }
                .disabled(state != .idle(action.current))
        }
        .classicRow()
    }

    /// ปุ่ม ↺ แสดงเมื่อเปลี่ยนจากค่าเริ่มต้น และไม่ได้กำลังอัด/ตรวจอยู่
    private var showsReset: Bool {
        guard case .idle = state else { return false }
        return action.isCustomized
    }

    @ViewBuilder
    private var label: some View {
        switch state {
        case .idle(let key): Text(key?.display ?? L("ตั้งคีย์…", "Set…")).monospaced()
        case .recording: Text(L("กดคีย์ลัดใหม่…", "Press shortcut…"))
        case .checking: HStack(spacing: 6) { ProgressView().controlSize(.small); Text(L("กำลังตรวจ…", "Checking…")) }
        }
    }
}

/// หน้าต่างถามยืนยันเมื่อคีย์ลัดซ้ำ
@MainActor
enum ConflictAlert {
    /// แสดงในหน้าต่างไม่เกินเท่านี้ ที่เหลือบอกเป็นจำนวน (เช่น ⌘C ซ้ำกับแทบทุกแอป)
    private static let maxLines = 10

    /// คืน true = ผู้ใช้ยืนยันใช้คีย์นี้ต่อ
    static func confirm(key: HotKey, for action: HotKeyAction, conflicts: [ShortcutConflict]) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("\(key.display) ซ้ำกับคีย์ลัดอื่น \(conflicts.count) จุด",
                              "\(key.display) conflicts with \(conflicts.count) other shortcut(s)")
        alert.informativeText = listText(conflicts) + "\n\n" + consequences(of: conflicts, previous: action.current)
        alert.addButton(withTitle: L("ยกเลิก", "Cancel"))  // ปุ่มแรก = ปุ่ม default (กด ⏎) → ปลอดภัยไว้ก่อน
        alert.addButton(withTitle: L("ใช้คีย์ลัดนี้ต่อ", "Use it anyway"))
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertSecondButtonReturn
    }

    private static func listText(_ conflicts: [ShortcutConflict]) -> String {
        var lines = conflicts.prefix(maxLines).map { "• " + $0.line }
        if conflicts.count > maxLines { lines.append(L("และอีก \(conflicts.count - maxLines) จุด", "and \(conflicts.count - maxLines) more")) }
        return lines.joined(separator: "\n")
    }

    /// อธิบายว่าถ้ากดใช้ต่อจะเกิดอะไรขึ้น
    private static func consequences(of conflicts: [ShortcutConflict], previous: HotKey?) -> String {
        var notes: [String] = []
        if conflicts.contains(where: { $0.swapWith == nil }) {
            notes.append(L("ถ้าใช้ต่อ MacHub จะดักคีย์นี้ก่อน คำสั่งเดิมของระบบหรือแอปนั้นจะใช้ไม่ได้ตอน MacHub เปิดอยู่",
                            "MacHub will catch this key first, so the original command won't work while MacHub is running."))
        }
        for other in conflicts.compactMap(\.swapWith) {
            if let previous {
                notes.append(L("ปุ่มลัด \"\(other.title)\" จะสลับไปใช้ \(previous.display) แทน",
                                "\"\(other.title)\" will switch to \(previous.display)."))
            } else {
                notes.append(L("ปุ่มลัด \"\(other.title)\" จะไม่มีคีย์ลัด", "\"\(other.title)\" will have no shortcut."))
            }
        }
        return notes.joined(separator: "\n")
    }
}
