import AppKit
import ApplicationServices

/// ตรวจและขอสิทธิ์ที่แอปต้องใช้
@MainActor
enum Permissions {
    /// Accessibility: ใช้ดักคีย์ลัด (⌘⇧V, ⌘⌥C) และล็อกคีย์บอร์ดตอนทำความสะอาด
    /// prompt = true จะเด้งหน้าต่างของระบบขึ้นมาถามผู้ใช้
    static func isAccessibilityTrusted(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    /// เปิดหน้า System Settings ตรงหัวข้อที่ต้องการ
    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    /// ฟีเจอร์ที่ต้องดักคีย์บอร์ด: ยังไม่ได้สิทธิ์ → ถามว่าจะเปิด System Settings ไหม แล้วคืน false
    static func requireAccessibility(granted: Bool, title: String) -> Bool {
        guard !granted else { return true }
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = L("ต้องอนุญาตสิทธิ์ Accessibility ให้ MacHub ก่อน", "MacHub needs Accessibility permission first.")
        alert.addButton(withTitle: L("เปิด System Settings", "Open System Settings"))
        alert.addButton(withTitle: L("ยกเลิก", "Cancel"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { openAccessibilitySettings() }
        return false
    }

    /// Full Disk Access: ใช้สแกนแคช log และถังขยะให้ครบ
    /// ระบบไม่มี API ถามตรงๆ → ลองอ่านโฟลเดอร์ที่ระบบป้องกันไว้ (~/Library/Safari) อ่านได้ = ได้สิทธิ์แล้ว
    static var hasFullDiskAccess: Bool {
        let probe = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Safari")
        return (try? FileManager.default.contentsOfDirectory(atPath: probe.path)) != nil
    }

    static func openFullDiskAccessSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
    }

    private static func open(_ urlString: String) {
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
}
