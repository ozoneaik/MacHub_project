import AppKit
import SMCKit
import SwiftUI

/// คุยกับตัวช่วยจัดการแบต (MacHubChargeHelper)
///
/// ตัวช่วยเป็น LaunchDaemon ของระบบ ทำงานตลอดแม้ไม่ได้เปิด MacHub
/// - ติดตั้งครั้งเดียว (ถามรหัส admin): copy ตัวช่วยไปไว้ที่ /Library/PrivilegedHelperTools,
///   เพิ่มกฎ sudo ให้ผู้ใช้คนนี้รันตัวช่วยได้โดยไม่ต้องใส่รหัส แล้วลงทะเบียน LaunchDaemon
/// - เปลี่ยนค่าตั้ง: `sudo -n ตัวช่วย set <json>` → ตัวช่วยเขียนไฟล์ค่าตั้ง → daemon ทำตามทันที
/// - อ่านสถานะ: daemon เขียนไฟล์สถานะทุก 10 วินาที (ทุกคนอ่านได้ ไม่ต้องใช้สิทธิ์)
@MainActor
final class BatteryManager: ObservableObject {
    enum InstallState {
        case notInstalled, needsUpdate, installed
    }

    @Published private(set) var config = ChargeConfig.default
    @Published private(set) var status: ChargeStatus?
    @Published private(set) var installState = InstallState.notInstalled
    @Published var errorMessage: String?

    var isInstalled: Bool { installState == .installed }

    /// สถานะเก่าเกิน 40 วินาที = daemon ไม่ทำงาน
    var isStatusFresh: Bool {
        guard let status else { return false }
        return Date().timeIntervalSince(status.updated) < 40
    }

    init() {
        checkInstallState()
        refresh()
    }

    /// อ่านค่าตั้ง + สถานะล่าสุดจากไฟล์ (เรียกทุก 2 วินาทีพร้อมอุณหภูมิ)
    func refresh() {
        if let data = FileManager.default.contents(atPath: ChargeHelperInfo.configPath),
           let config = try? JSONDecoder.charge.decode(ChargeConfig.self, from: data) {
            if config != self.config { self.config = config }
        }
        if let data = FileManager.default.contents(atPath: ChargeHelperInfo.statusPath),
           let status = try? JSONDecoder.charge.decode(ChargeStatus.self, from: data) {
            // ตั้งค่าเฉพาะตอนเปลี่ยน → หน้าตั้งค่าแบตไม่ต้องวาดใหม่ทุก 2 วินาที
            if status != self.status { self.status = status }
        } else if self.status != nil {
            self.status = nil
        }
    }

    func checkInstallState() {
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: ChargeHelperInfo.installedPath),
              fm.fileExists(atPath: ChargeHelperInfo.sudoersPath)
        else {
            installState = .notInstalled
            return
        }
        let versionOK = installedHelperVersion() == ChargeHelperInfo.version
        let daemonOK = fm.fileExists(atPath: ChargeHelperInfo.daemonPlistPath)
        installState = versionOK && daemonOK ? .installed : .needsUpdate
    }

    // MARK: - เปลี่ยนค่าตั้ง

    /// Binding สำหรับ UI: อ่านจาก config, เขียนผ่าน update (สั่งตัวช่วย)
    func binding<T>(_ keyPath: WritableKeyPath<ChargeConfig, T>) -> Binding<T> {
        Binding(get: { self.config[keyPath: keyPath] },
                set: { value in self.update { $0[keyPath: keyPath] = value } })
    }

    func update(_ change: (inout ChargeConfig) -> Void) {
        var newConfig = config
        change(&newConfig)
        newConfig = newConfig.sanitized()
        guard newConfig != config else { return }

        guard isInstalled else {
            errorMessage = L("ต้องติดตั้งตัวช่วยก่อน", "Install the helper first")
            return
        }
        guard let data = try? JSONEncoder.charge.encode(newConfig) else { return }
        let result = runHelperWithSudo(["set", String(decoding: data, as: UTF8.self)])
        if result.ok {
            config = newConfig
            errorMessage = nil
        } else {
            errorMessage = L("บันทึกค่าไม่สำเร็จ", "Couldn't save") + ": \(result.output)"
        }
    }

    // MARK: - ติดตั้ง / ถอน

    /// ติดตั้ง/อัปเดตตัวช่วย (ระบบจะถามรหัส admin)
    func install() {
        errorMessage = nil
        guard let source = Bundle.main.executableURL?.deletingLastPathComponent()
                .appendingPathComponent(ChargeHelperInfo.bundledName).path,
              FileManager.default.fileExists(atPath: source)
        else {
            errorMessage = L("ไม่พบตัวช่วยในแอป (ต้องติดตั้งด้วย build.sh install)", "Helper not found in the app (install with build.sh install)")
            return
        }
        // ชื่อผู้ใช้จะถูกเขียนลงกฎ sudo → รับเฉพาะตัวอักษรที่ปลอดภัย
        let user = NSUserName()
        guard !user.isEmpty, user.allSatisfy({ $0.isLetter || $0.isNumber || "._-".contains($0) }) else {
            errorMessage = L("ชื่อผู้ใช้มีตัวอักษรที่ใช้ไม่ได้", "Your user name has unsupported characters")
            return
        }

        let target = ChargeHelperInfo.installedPath
        let script = """
        set -e
        install -d -o root -g wheel -m 755 /Library/PrivilegedHelperTools
        install -o root -g wheel -m 755 '\(source)' '\(target)'
        tmp=$(mktemp)
        echo '\(user) ALL=(root) NOPASSWD: \(target)' > $tmp
        /usr/sbin/visudo -cf $tmp
        install -o root -g wheel -m 440 $tmp \(ChargeHelperInfo.sudoersPath)
        rm -f $tmp
        '\(target)' install-daemon
        """
        let escaped = script
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let appleScript = """
        do shell script "\(escaped)" with prompt "\(L("MacHub ต้องติดตั้งตัวช่วยสำหรับจัดการการชาร์จแบต", "MacHub needs to install a helper to manage battery charging"))" with administrator privileges
        """

        NSApp.activate(ignoringOtherApps: true)  // ให้หน้าต่างถามรหัสขึ้นมาข้างหน้า
        var error: NSDictionary?
        NSAppleScript(source: appleScript)?.executeAndReturnError(&error)
        if let error, (error[NSAppleScript.errorNumber] as? Int) != -128 {  // -128 = กดยกเลิก
            errorMessage = L("ติดตั้งไม่สำเร็จ", "Install failed") + ": \(error[NSAppleScript.errorMessage] ?? "")"
        }
        checkInstallState()
        if isInstalled { migrateOldLimit() }
        refresh()
    }

    func uninstall() {
        let result = runHelperWithSudo(["uninstall"])
        if !result.ok { errorMessage = L("ถอนการติดตั้งไม่สำเร็จ", "Uninstall failed") + ": \(result.output)" }
        checkInstallState()
        config = .default
        refresh()
    }

    /// MacHub รุ่นก่อนจำ % ไว้ใน UserDefaults → ย้ายไปไว้ในค่าตั้งของตัวช่วย
    private func migrateOldLimit() {
        let key = AppSettings.Key.legacyChargeLimit.rawValue
        let oldLimit = UserDefaults.standard.integer(forKey: key)
        guard oldLimit > 0 else { return }
        UserDefaults.standard.removeObject(forKey: key)
        refresh()
        update { $0.limit = oldLimit }
    }

    // MARK: - เรียกตัวช่วย

    private func installedHelperVersion() -> String? {
        run(ChargeHelperInfo.installedPath, ["--version"]).output
    }

    private func runHelperWithSudo(_ arguments: [String]) -> (ok: Bool, output: String) {
        // -n = ห้ามถามรหัส (กฎ sudo ที่ติดตั้งไว้อนุญาตแล้ว)
        let result = run("/usr/bin/sudo", ["-n", ChargeHelperInfo.installedPath] + arguments)
        if result.output.contains("password") {
            installState = .needsUpdate
            return (false, L("กฎ sudo หายไป — กดติดตั้งตัวช่วยใหม่", "The sudo rule is missing — reinstall the helper"))
        }
        return result
    }

    private func run(_ path: String, _ arguments: [String]) -> (ok: Bool, output: String) {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (false, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return (process.terminationStatus == 0, output)
    }

    // MARK: - ข้อความสถานะ

    /// สถานะล่าสุดจาก daemon (nil = ยังไม่ได้ติดตั้ง หรือ daemon ไม่ตอบ)
    var freshStatus: ChargeStatus? {
        guard isInstalled, isStatusFresh else { return nil }
        return status
    }

    /// เช่น "แบต 80% · หยุดชาร์จแล้ว (ถึง 80%) · 31.2°C"
    var statusLine: String {
        guard isInstalled else { return L("ยังไม่ได้ติดตั้งตัวช่วย", "Helper not installed") }
        guard let status = freshStatus else { return L("⚠️ ตัวช่วยไม่ตอบ", "⚠️ Helper not responding") }
        var text = L("แบต", "Battery") + " \(status.percent)% · " + chargeState(status)
        if let temperature = status.temperature {
            text += " · " + temperature.celsiusText()
        }
        return text
    }

    /// เช่น "หยุดชาร์จแล้ว (ถึง 80%)"
    func chargeState(_ status: ChargeStatus) -> String {
        if !status.onAC { return L("ใช้แบต (ไม่ได้เสียบสาย)", "On battery (unplugged)") }
        if status.discharging { return L("กำลัง discharge (ใช้แบตทั้งที่เสียบสาย)", "Discharging (on battery while plugged in)") }
        if status.heatHold { return L("หยุดชาร์จ: แบตร้อน", "Paused: battery is hot") }
        if status.inhibited { return L("หยุดชาร์จแล้ว (ถึง \(config.limit)%)", "Paused (reached \(config.limit)%)") }
        if status.isCharging { return config.isLimitOn ? L("กำลังชาร์จถึง \(config.limit)%", "Charging to \(config.limit)%") : L("กำลังชาร์จ", "Charging") }
        return L("เสียบสาย · ไม่ได้ชาร์จ", "Plugged in · not charging")
    }
}
