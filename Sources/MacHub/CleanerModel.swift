import AppKit
import SwiftUI

/// สถานะทั้งหมดของหน้าต่าง "ล้างเครื่อง": อยู่หน้าไหน, สแกนเจออะไร, เลือกอะไรไว้
@MainActor
final class CleanerModel: ObservableObject {
    enum Phase { case start, scanning, results, done }
    enum ScanStatus { case waiting, scanning, finished }

    @Published var phase: Phase = .start
    /// หมวดที่เปิดสวิตช์ไว้ในหน้าเริ่มสแกน
    @Published var enabled = Set(CleanCategory.allCases)
    /// หมวดที่กำลังดูรายละเอียดในหน้าผลการสแกน
    @Published var focused: CleanCategory = .appCaches
    /// รายการที่ติ๊กไว้ (เก็บเป็น URL)
    @Published var selected: Set<URL> = []
    @Published var isConfirming = false

    @Published private(set) var scanOrder: [CleanCategory] = []
    @Published private(set) var statuses: [CleanCategory: ScanStatus] = [:]
    @Published private(set) var results: [CleanCategory: [CleanItem]] = [:]
    @Published private(set) var isCleaning = false
    @Published private(set) var outcome = CleanOutcome()
    @Published private(set) var disk = DiskSpace.current()

    private var scanTask: Task<Void, Never>?

    // MARK: - สแกน

    func startScan() {
        scanOrder = CleanCategory.allCases.filter(enabled.contains)
        statuses = Dictionary(uniqueKeysWithValues: scanOrder.map { ($0, ScanStatus.waiting) })
        results = [:]
        selected = []
        phase = .scanning
        scanTask = Task { await runScan() }
    }

    func cancelScan() {
        scanTask?.cancel()
        scanTask = nil
        phase = .start
    }

    /// กลับไปหน้าเริ่ม (ล้างผลเก่าทิ้ง)
    func startOver() {
        results = [:]
        selected = []
        outcome = CleanOutcome()
        refreshDisk()
        phase = .start
    }

    func refreshDisk() {
        disk = DiskSpace.current()
    }

    /// สแกนทีละหมวด หมวดไหนเสร็จก็แสดงผลทันที
    private func runScan() async {
        for category in scanOrder {
            statuses[category] = .scanning
            // nil = ถูกยกเลิก / เช็กซ้ำเผื่อกดยกเลิกตอนหมวดนี้เพิ่งเสร็จพอดี
            guard let found = await Self.scanInBackground(category), !Task.isCancelled else { return }
            results[category] = found.sorted { $0.bytes > $1.bytes }
            selected.formUnion(found.filter(\.isSuggested).map(\.url))
            statuses[category] = .finished
        }
        focused = foundCategories.first ?? focused
        phase = .results
    }

    /// งานหนักไปทำบน background thread — Task ที่เรียกถูกยกเลิก งานข้างในหยุดตาม
    private nonisolated static func scanInBackground(_ category: CleanCategory) async -> [CleanItem]? {
        let work = Task.detached(priority: .utility) { try DiskScanner().scan(category) }
        return await withTaskCancellationHandler {
            try? await work.value
        } onCancel: {
            work.cancel()
        }
    }

    /// ความคืบหน้า 0...1 (นับจากจำนวนหมวดที่สแกนเสร็จ)
    var scanProgress: Double {
        guard !scanOrder.isEmpty else { return 0 }
        let finished = statuses.values.filter { $0 == .finished }.count
        return Double(finished) / Double(scanOrder.count)
    }

    // MARK: - ผลการสแกน

    /// หมวดที่เจอของ (หมวดว่างไม่แสดง)
    var foundCategories: [CleanCategory] { scanOrder.filter { !items(in: $0).isEmpty } }
    var allItems: [CleanItem] { scanOrder.flatMap { items(in: $0) } }
    var selectedItems: [CleanItem] { allItems.filter { selected.contains($0.url) } }

    func items(in category: CleanCategory) -> [CleanItem] { results[category] ?? [] }

    func selectedItems(in category: CleanCategory) -> [CleanItem] {
        items(in: category).filter { selected.contains($0.url) }
    }

    func checkState(of category: CleanCategory) -> CheckState {
        let chosen = selectedItems(in: category).count
        if chosen == 0 { return .off }
        return chosen == items(in: category).count ? .on : .mixed
    }

    func toggle(_ item: CleanItem) {
        if selected.contains(item.url) { selected.remove(item.url) } else { selected.insert(item.url) }
    }

    /// ติ๊กทั้งหมวด หรือเอาออกทั้งหมวด (ถ้าติ๊กครบอยู่แล้ว)
    func toggle(_ category: CleanCategory) {
        let urls = items(in: category).map(\.url)
        if checkState(of: category) == .on { selected.subtract(urls) } else { selected.formUnion(urls) }
    }

    func selectSuggested() {
        selected = Set(allItems.filter(\.isSuggested).map(\.url))
    }

    /// สวิตช์เปิด/ปิดหมวดในหน้าเริ่มสแกน
    func binding(for category: CleanCategory) -> Binding<Bool> {
        Binding(
            get: { self.enabled.contains(category) },
            set: { isOn in
                if isOn { self.enabled.insert(category) } else { self.enabled.remove(category) }
            }
        )
    }

    // MARK: - ลบ

    func clean(permanently: Bool) {
        let targets = selectedItems
        isConfirming = false
        isCleaning = true
        Task {
            outcome = await Task.detached(priority: .userInitiated) {
                FileRemover.remove(targets, permanently: permanently)
            }.value
            isCleaning = false
            refreshDisk()
            phase = .done
        }
    }
}

/// ลบไฟล์จริง — เรียกจาก background thread
enum FileRemover {
    static var trashURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
    }

    /// ล้างถังขยะก่อนเสมอ ไม่งั้นของที่เพิ่งย้ายเข้าไปจะโดนล้างทิ้งไปด้วย
    static func remove(_ targets: [CleanItem], permanently: Bool) -> CleanOutcome {
        var outcome = CleanOutcome()
        let ordered = targets.sorted { $0.category == .trash && $1.category != .trash }
        for item in ordered {
            do {
                if try remove(item, permanently: permanently) {
                    outcome.deletedBytes += item.bytes
                } else {
                    outcome.trashedBytes += item.bytes
                }
            } catch {
                outcome.failedCount += 1  // เช่น แอปอื่นใช้อยู่ หรือไม่มีสิทธิ์
            }
        }
        return outcome
    }

    /// คืน true = ลบถาวร / false = ย้ายไปถังขยะ
    private static func remove(_ item: CleanItem, permanently: Bool) throws -> Bool {
        let fileManager = FileManager.default
        if item.category == .trash {
            // ถังขยะ: ลบของข้างในถาวร (ตัวโฟลเดอร์ .Trash ต้องอยู่)
            for url in try fileManager.contentsOfDirectory(at: item.url, includingPropertiesForKeys: nil) {
                try fileManager.removeItem(at: url)
            }
            return true
        }
        if permanently {
            try fileManager.removeItem(at: item.url)
        } else {
            try fileManager.trashItem(at: item.url, resultingItemURL: nil)
        }
        return permanently
    }
}
