import AppKit
import Darwin
import SwiftUI

// MARK: - ข้อมูล

/// process 1 ตัวกับ RAM ที่ใช้ (ค่าเดียวกับช่อง Memory ใน Activity Monitor)
struct MemoryProcess: Identifiable, Equatable, Sendable {
    let id: pid_t
    let name: String
    let bytes: Int64
    /// ที่อยู่ไฟล์โปรแกรม (nil = อ่านไม่ได้) ใช้หาไอคอน
    let path: String?

    /// ไฟล์ที่ใช้ดึงไอคอน: แอปชั้นนอกสุด (Helper ของ Chrome → ไอคอน Chrome) ไม่ใช่แอป = ตัวโปรแกรมเอง
    var iconPath: String? {
        guard let path, let app = path.range(of: ".app/") else { return path }
        return String(path[..<app.lowerBound]) + ".app"
    }
}

/// อ่าน process ที่ใช้ RAM มากสุดผ่าน /usr/bin/top
/// ทำไมไม่เรียก proc_pid_rusage เอง: แอปที่ไม่ใช่ root อ่านได้แค่ process ของตัวเอง
/// จะไม่เห็นของระบบ เช่น WindowServer — ส่วน top ของ macOS มีสิทธิ์อ่านได้ครบ
enum TopMemoryReader {
    /// nil = เรียก top ไม่สำเร็จ
    static func read(count: Int) async -> [MemoryProcess]? {
        await Task.detached(priority: .utility) {
            guard let output = try? runTop(count: count) else { return nil }
            let processes = parse(output)
            return processes.isEmpty ? nil : processes
        }.value
    }

    private static func runTop(count: Int) throws -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/top")
        process.arguments = ["-l", "1", "-o", "mem", "-n", "\(count)", "-stats", "pid,mem,command"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    /// เอาเฉพาะแถวหลังหัวตาราง "PID MEM COMMAND" (ก่อนหน้านั้นเป็นสรุปของทั้งเครื่อง)
    static func parse(_ output: String, pathOf: (pid_t) -> String? = executablePath) -> [MemoryProcess] {
        output.split(separator: "\n")
            .drop { !$0.hasPrefix("PID") }
            .dropFirst()
            .compactMap { line in
                let fields = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
                guard fields.count == 3, let pid = pid_t(fields[0]), let bytes = bytes(from: fields[1]) else { return nil }
                let path = pathOf(pid)
                let command = fields[2].trimmingCharacters(in: .whitespaces)
                return MemoryProcess(id: pid, name: fullName(command: command, path: path), bytes: bytes, path: path)
            }
    }

    /// เช่น "830M" → ไบต์ (top อาจต่อท้ายด้วย + / - เพื่อบอกว่าเพิ่มหรือลด)
    static func bytes(from text: Substring) -> Int64? {
        let trimmed = text.trimmingCharacters(in: CharacterSet(charactersIn: "+-"))
        let units: [Character: Double] = ["B": 1, "K": 1_024, "M": 1_048_576, "G": 1_073_741_824]
        guard let unit = trimmed.last.flatMap({ units[$0] }), let value = Double(trimmed.dropLast()) else { return nil }
        return Int64(value * unit)
    }

    /// top ตัดชื่อเหลือ 16 ตัวอักษร → ใช้ชื่อเต็มจากไฟล์ ถ้าเป็นชื่อเดียวกัน
    private static func fullName(command: String, path: String?) -> String {
        guard let file = path.map({ ($0 as NSString).lastPathComponent }), file.hasPrefix(command) else { return command }
        return file
    }

    private static func executablePath(_ pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))  // = PROC_PIDPATHINFO_MAXSIZE
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }
}

// MARK: - กล่องใน dashboard

/// process ที่ใช้ RAM มากสุด — อ่านเฉพาะตอน popover เปิดอยู่
struct TopMemorySection: View {
    let count: Int
    /// popover เปิดอยู่ไหม (ปิดแล้ว SwiftUI ไม่ยกเลิก .task ให้ ต้องบอกเอง)
    let isActive: Bool
    @State private var processes: [MemoryProcess] = []
    @State private var failed = false

    private static let refreshInterval = Duration.seconds(5)
    private static let rowHeight: CGFloat = 28
    /// เกินนี้ให้เลื่อนดูแทน popover จะได้ไม่สูงเกินจอ
    private static let maxVisibleRows = 5

    var body: some View {
        ClassicSection(header: L("ใช้ RAM มากสุด", "Top memory use")) {
            ScrollView {
                VStack(spacing: 0) {
                    // จองที่ครบทุกแถวตั้งแต่แรก → popover ไม่ขยับตอนข้อมูลมาถึง
                    ForEach(0..<count, id: \.self) { index in
                        TopMemoryRow(process: index < processes.count ? processes[index] : nil)
                            .frame(height: Self.rowHeight)
                            .overlay(alignment: .top) { if index > 0 { ClassicDivider() } }
                    }
                }
            }
            .frame(height: CGFloat(min(count, Self.maxVisibleRows)) * Self.rowHeight)
            .overlay {
                if processes.isEmpty {
                    Text(failed ? L("อ่านไม่ได้", "Unavailable") : L("กำลังอ่าน…", "Reading…"))
                        .font(Classic.font(12))
                        .foregroundStyle(.secondary)
                }
            }
        }
        // ค่าเปลี่ยน → SwiftUI ยกเลิก task เดิมแล้วเริ่มใหม่ (0 = popover ปิดอยู่)
        .task(id: isActive ? count : 0) {
            if isActive { await refreshUntilClosed() }
        }
    }

    private func refreshUntilClosed() async {
        while !Task.isCancelled {
            let latest = await TopMemoryReader.read(count: count)
            if Task.isCancelled { return }
            failed = latest == nil
            processes = latest ?? []
            try? await Task.sleep(for: Self.refreshInterval)
        }
    }
}

private struct TopMemoryRow: View {
    let process: MemoryProcess?

    var body: some View {
        HStack(spacing: 8) {
            if let process {
                ProcessIcon(path: process.iconPath)
                Text(process.name).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 6)
                Text(process.bytes.memoryText)
                    .classicValue()
                    .layoutPriority(1)
            }
        }
        .font(Classic.font(13, bold: true))
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(process.map { "\($0.name) · PID \($0.id)" } ?? "")
    }
}

/// แยกเป็น view ของตัวเอง → หาไอคอนใหม่เฉพาะตอน path เปลี่ยน ไม่ใช่ทุกครั้งที่ตัวเลข RAM ขยับ
private struct ProcessIcon: View {
    let path: String?

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: path ?? ""))
            .resizable()
            .frame(width: 18, height: 18)
            .accessibilityHidden(true)
    }
}
