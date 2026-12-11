import Foundation

/// สแกนดิสก์หาไฟล์ที่น่าจะลบได้ — อ่านอย่างเดียว ไม่ลบอะไรทั้งสิ้น
/// ต้องเรียกจาก background thread (บางหมวดเดินทั้งโฟลเดอร์ home ใช้เวลาหลายวินาที)
struct DiskScanner {
    // เกณฑ์ของแต่ละหมวด
    static let oldDownloadDays = 90
    static let largeFileDays = 180
    static let largeFileBytes: Int64 = 500_000_000
    /// โฟลเดอร์ build ที่แก้ไขภายในกี่วัน = ถือว่ายังใช้อยู่ ไม่ติ๊กให้
    static let inUseDays = 7
    /// โฟลเดอร์ที่มักเก็บโปรเจค (หา node_modules / .build ในนี้)
    static let projectRoots = ["workspace", "development", "Developer", "Projects", "Documents"]
    /// ชื่อโฟลเดอร์ build ที่สร้างใหม่ได้
    static let buildFolderNames: Set<String> = ["node_modules", ".build"]

    private let fileManager = FileManager.default
    private let home = FileManager.default.homeDirectoryForCurrentUser

    /// สแกนหนึ่งหมวด — โยน CancellationError ถ้าผู้ใช้กดยกเลิก
    func scan(_ category: CleanCategory) throws -> [CleanItem] {
        switch category {
        case .appCaches: return try children(of: "Library/Caches", category: category)
        case .logs: return try children(of: "Library/Logs", category: category)
        case .developer: return try developerItems()
        case .trash: return try trashItems()
        case .oldDownloads: return try oldDownloads()
        case .largeOldFiles: return try largeOldFiles()
        }
    }

    // MARK: - แต่ละหมวด

    /// โฟลเดอร์ย่อยแต่ละอันใน path นั้น = 1 รายการ (เช่น แคชของแต่ละแอป)
    private func children(of relativePath: String, category: CleanCategory) throws -> [CleanItem] {
        try contents(of: home.appendingPathComponent(relativePath))
            .compactMap { try makeItem($0, category: category) }
    }

    /// Xcode DerivedData + node_modules / .build ของทุกโปรเจค
    private func developerItems() throws -> [CleanItem] {
        let derivedData = home.appendingPathComponent("Library/Developer/Xcode/DerivedData")
        var items = try [makeItem(derivedData, category: .developer, name: "Xcode DerivedData")].compactMap { $0 }
        for folder in try buildFolders() {
            let project = folder.deletingLastPathComponent().lastPathComponent
            let item = try makeItem(folder, category: .developer, name: "\(folder.lastPathComponent) · \(project)",
                                    inUse: isUsed(folder, withinDays: Self.inUseDays))
            if let item { items.append(item) }
        }
        return items
    }

    /// ถังขยะทั้งถัง = 1 รายการ (ลบ = ล้างถังถาวร)
    private func trashItems() throws -> [CleanItem] {
        let trash = home.appendingPathComponent(".Trash")
        return try [makeItem(trash, category: .trash, name: L("ถังขยะ", "Trash"))].compactMap { $0 }
    }

    /// ไฟล์ใน Downloads ที่ไม่ได้เปิดนาน
    private func oldDownloads() throws -> [CleanItem] {
        try contents(of: home.appendingPathComponent("Downloads"))
            .filter { !isUsed($0, withinDays: Self.oldDownloadDays) }
            .compactMap { try makeItem($0, category: .oldDownloads) }
    }

    /// ไฟล์ใหญ่ที่ไม่ได้เปิดนานทั่วโฟลเดอร์ home
    /// ข้าม Library (iCloud อยู่ในนี้), ถังขยะ, Downloads (มีหมวดของตัวเอง), ไฟล์ซ่อน และข้างใน .app / Photos Library
    private func largeOldFiles() throws -> [CleanItem] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey]
        let skipped = Set(["Library", ".Trash", "Downloads"].map { home.appendingPathComponent($0).path })
        guard let walker = fileManager.enumerator(at: home, includingPropertiesForKeys: keys,
                                                  options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { return [] }
        var items: [CleanItem] = []
        for case let url as URL in walker {
            try Task.checkCancellation()
            if skipped.contains(url.path) { walker.skipDescendants(); continue }
            let values = try? url.resourceValues(forKeys: Set(keys))
            let bytes = Int64(values?.totalFileAllocatedSize ?? 0)
            guard values?.isRegularFile == true, bytes >= Self.largeFileBytes,
                  !isUsed(url, withinDays: Self.largeFileDays) else { continue }
            items.append(CleanItem(url: url, category: .largeOldFiles, name: url.lastPathComponent,
                                   bytes: bytes, lastUsed: lastUsedDate(of: url)))
        }
        return items
    }

    // MARK: - ตัวช่วย

    /// สร้างรายการจาก path (ว่างเปล่าหรืออ่านไม่ได้ = nil ไม่ต้องแสดง)
    private func makeItem(_ url: URL, category: CleanCategory, name: String? = nil,
                          inUse: Bool = false) throws -> CleanItem? {
        let lastUsed = lastUsedDate(of: url)  // อ่านก่อนเดินในโฟลเดอร์
        let bytes = try allocatedSize(of: url)
        guard bytes > 0 else { return nil }
        return CleanItem(url: url, category: category, name: name ?? url.lastPathComponent,
                         bytes: bytes, lastUsed: lastUsed, isInUse: inUse)
    }

    /// ขนาดที่กินดิสก์จริง — ถ้าเป็นโฟลเดอร์ รวมทุกไฟล์ข้างใน
    private func allocatedSize(of url: URL) throws -> Int64 {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey]
        let own = try? url.resourceValues(forKeys: keys)
        if own?.isRegularFile == true { return Int64(own?.totalFileAllocatedSize ?? 0) }
        guard let walker = fileManager.enumerator(at: url, includingPropertiesForKeys: Array(keys)) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in walker {
            try Task.checkCancellation()
            let values = try? file.resourceValues(forKeys: keys)
            if values?.isRegularFile == true { total += Int64(values?.totalFileAllocatedSize ?? 0) }
        }
        return total
    }

    /// หา node_modules / .build ในโฟลเดอร์โปรเจค (ลึกไม่เกิน 5 ชั้น ไม่เข้าไปใน .git หรือโฟลเดอร์ซ่อนอื่น)
    private func buildFolders() throws -> [URL] {
        var found: [URL] = []
        for root in Self.projectRoots.map({ home.appendingPathComponent($0) }) {
            guard let walker = fileManager.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                      options: [.skipsPackageDescendants]) else { continue }
            for case let url as URL in walker {
                try Task.checkCancellation()
                guard isDirectory(url) else { continue }
                let name = url.lastPathComponent
                if Self.buildFolderNames.contains(name) {
                    found.append(url)
                    walker.skipDescendants()
                } else if name.hasPrefix(".") || walker.level >= 5 {
                    walker.skipDescendants()
                }
            }
        }
        return found
    }

    private func contents(of folder: URL) -> [URL] {
        (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                              options: .skipsHiddenFiles)) ?? []
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
    }

    /// วันที่ใช้ล่าสุด: ไฟล์ = เปิดหรือแก้ไขล่าสุด (อันที่ใหม่กว่า)
    /// โฟลเดอร์ = แก้ไขล่าสุดเท่านั้น (วันที่เปิดของโฟลเดอร์เปลี่ยนทุกครั้งที่ถูกสแกน ใช้ไม่ได้)
    private func lastUsedDate(of url: URL) -> Date? {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .contentAccessDateKey, .contentModificationDateKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
        if values.isDirectory == true { return values.contentModificationDate }
        return [values.contentAccessDate, values.contentModificationDate].compactMap { $0 }.max()
    }

    /// ใช้งานภายในกี่วันที่ผ่านมาไหม (ไม่รู้วันที่ = ถือว่าใช้อยู่ ปลอดภัยไว้ก่อน)
    private func isUsed(_ url: URL, withinDays days: Int) -> Bool {
        guard let date = lastUsedDate(of: url) else { return true }
        return date > Date.now.addingTimeInterval(-Double(days) * 86_400)
    }
}
