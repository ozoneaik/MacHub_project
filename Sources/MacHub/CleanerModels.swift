import Foundation
import SwiftUI

// MARK: - ข้อมูลของฟีเจอร์ "ล้างเครื่อง"

/// หมวดไฟล์ที่สแกนได้ — ลำดับใน enum = ลำดับที่สแกนและแสดงผล
enum CleanCategory: String, CaseIterable, Identifiable {
    case appCaches, logs, developer, trash, oldDownloads, largeOldFiles

    var id: String { rawValue }

    var title: String {
        switch self {
        case .appCaches: L("แคชของระบบและแอป", "System & app caches")
        case .logs: L("Log และรายงานแครช", "Logs & crash reports")
        case .developer: L("ไฟล์ของนักพัฒนา", "Developer files")
        case .trash: L("ถังขยะ", "Trash")
        case .oldDownloads: L("Downloads เก่า", "Old downloads")
        case .largeOldFiles: L("ไฟล์ใหญ่และเก่า", "Large & old files")
        }
    }

    /// คำอธิบายสั้นใต้ชื่อ (หน้าเริ่มสแกน)
    var subtitle: String {
        switch self {
        case .appCaches: "~/Library/Caches"
        case .logs: "~/Library/Logs, DiagnosticReports"
        case .developer: "Xcode DerivedData, .build, node_modules"
        case .trash: L("ไฟล์ที่ลบไปแล้วแต่ยังกินพื้นที่", "Deleted files still taking up space")
        case .oldDownloads: L("ไม่ได้เปิดเกิน \(DiskScanner.oldDownloadDays) วัน", "Not opened in \(DiskScanner.oldDownloadDays) days")
        case .largeOldFiles: L("ใหญ่กว่า 500 MB และไม่ได้เปิดเกิน 6 เดือน", "Over 500 MB, not opened in 6 months")
        }
    }

    /// คำอธิบายหัวรายการ (หน้าผลการสแกน)
    var explanation: String {
        switch self {
        case .appCaches: L("ไฟล์ชั่วคราวที่แอปเก็บไว้ให้เปิดเร็วขึ้น ลบได้ แอปจะสร้างใหม่เองเมื่อต้องใช้",
                           "Temporary files apps keep to load faster. Safe to remove — apps rebuild them when needed.")
        case .logs: L("บันทึกการทำงานและรายงานแครชเก่า ไม่จำเป็นต่อการใช้งาน", "Old activity logs and crash reports. Not needed to use your Mac.")
        case .developer: L("ไฟล์ build ชั่วคราว Xcode, SwiftPM และ npm จะสร้างใหม่ตอน build ครั้งถัดไป",
                           "Temporary build files. Xcode, SwiftPM and npm recreate them on the next build.")
        case .trash: L("ของที่ย้ายไปถังขยะแล้ว ล้างแล้วกู้คืนไม่ได้", "Items already in the Trash. Emptying it can't be undone.")
        case .oldDownloads: L("ไฟล์ที่ดาวน์โหลดมานานและไม่ได้เปิด ตรวจดูก่อนว่าไม่ต้องใช้แล้ว",
                              "Downloads you haven't opened in a long time. Check you no longer need them.")
        case .largeOldFiles: L("ไฟล์ขนาดใหญ่ที่ไม่ได้เปิดนาน ตรวจดูก่อนว่าไม่ต้องใช้แล้ว",
                               "Big files you haven't opened in a long time. Check you no longer need them.")
        }
    }

    /// ชื่อ SF Symbol
    var icon: String {
        switch self {
        case .appCaches: "shippingbox.fill"
        case .logs: "doc.text.fill"
        case .developer: "chevron.left.forwardslash.chevron.right"
        case .trash: "trash.fill"
        case .oldDownloads: "arrow.down.circle.fill"
        case .largeOldFiles: "internaldrive.fill"
        }
    }

    var color: Color {
        switch self {
        case .appCaches: .blue
        case .logs: .gray
        case .developer: .orange
        case .trash: .red
        case .oldDownloads: .teal
        case .largeOldFiles: .purple
        }
    }

    /// true = ปลอดภัย ลบได้เลย (ติ๊กให้อัตโนมัติ) / false = ควรตรวจก่อน
    var isSafe: Bool { self != .oldDownloads && self != .largeOldFiles }
}

/// ไฟล์หรือโฟลเดอร์ 1 รายการที่น่าจะลบได้
struct CleanItem: Identifiable, Hashable {
    let url: URL
    let category: CleanCategory
    let name: String
    let bytes: Int64
    let lastUsed: Date?
    /// เพิ่งใช้งาน (เช่นโปรเจคที่เพิ่ง build) → ไม่ติ๊กให้ แม้อยู่หมวดปลอดภัย
    var isInUse = false

    var id: URL { url }
    /// ติ๊กให้อัตโนมัติหลังสแกนเสร็จ
    var isSuggested: Bool { category.isSafe && !isInUse }
}

/// ผลการลบ: ย้ายไปถังขยะเท่าไหร่ / ลบถาวรเท่าไหร่ / ลบไม่สำเร็จกี่รายการ
struct CleanOutcome {
    var trashedBytes: Int64 = 0
    var deletedBytes: Int64 = 0
    var failedCount = 0
}

/// พื้นที่ของไดรฟ์ที่ติดตั้งระบบ
struct DiskSpace {
    let name: String
    let total: Int64
    let available: Int64

    var used: Int64 { total - available }
    var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }

    static func current() -> DiskSpace {
        let keys: Set<URLResourceKey> = [.volumeLocalizedNameKey, .volumeTotalCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey]
        let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys)
        return DiskSpace(name: values?.volumeLocalizedName ?? "Macintosh HD",
                         total: Int64(values?.volumeTotalCapacity ?? 0),
                         available: values?.volumeAvailableCapacityForImportantUsage ?? 0)
    }
}

extension Int64 {
    /// เช่น 4_600_000_000 → "4.6 GB"
    var byteText: String { ByteCountFormatter.string(fromByteCount: self, countStyle: .file) }
}

extension Sequence where Element == CleanItem {
    /// ขนาดรวมของทุกรายการ
    var totalBytes: Int64 { reduce(0) { $0 + $1.bytes } }
}

extension Date {
    /// เช่น "ใช้ล่าสุด 2 เดือนที่แล้ว"
    var lastUsedText: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = AppLanguage.locale
        return L("ใช้ล่าสุด ", "Last used ") + formatter.localizedString(for: self, relativeTo: .now)
    }
}
