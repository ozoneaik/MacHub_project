import Foundation

/// รอบการอ่านค่าของแต่ละเซ็นเซอร์ (วินาที)
/// key = ชื่อ key ใน SMC (เช่น "Tp0D") หรือ "ram" — เก็บเฉพาะตัวที่ไม่ใช่ค่าเริ่มต้น
struct SensorIntervals: Equatable {
    static let ramKey = "ram"
    static let defaultSeconds = Int(AppConstants.refreshInterval)
    /// ตัวเลือกในหน้าตั้งค่า
    static let choices = [1, 2, 3, 5, 10, 15, 30, 60, 120, 300]
    /// timer มาช้า/เร็วได้นิดหน่อย → เผื่อไว้ ไม่งั้นบางรอบจะข้ามไปรอบถัดไป
    private static let slack: TimeInterval = 0.25

    var custom: [String: Int] = [:]

    func seconds(for key: String) -> Int {
        custom[key] ?? Self.defaultSeconds
    }

    /// ตั้งค่าให้หลาย key พร้อมกัน (ตั้งเท่าค่าเริ่มต้น = ลบออก ไม่ต้องเก็บ)
    mutating func set(_ seconds: Int, for keys: [String]) {
        for key in keys {
            custom[key] = seconds == Self.defaultSeconds ? nil : seconds
        }
    }

    /// ค่าของหลาย key: เท่ากันหมด = ค่านั้น / ไม่เท่ากัน = nil ("หลายค่า")
    func commonSeconds(for keys: [String]) -> Int? {
        let values = Set(keys.map(seconds(for:)))
        return values.count == 1 ? values.first : nil
    }

    /// ถึงรอบอ่านแล้วไหม (ยังไม่เคยอ่าน = ถึงแล้ว)
    func isDue(_ key: String, lastRead: Date?, now: Date) -> Bool {
        Self.isDue(every: seconds(for: key), lastRead: lastRead, now: now)
    }

    static func isDue(every seconds: Int, lastRead: Date?, now: Date) -> Bool {
        guard let lastRead else { return true }
        return now.timeIntervalSince(lastRead) + slack >= Double(seconds)
    }

    /// รอบของ timer = ห.ร.ม. ของทุกค่า → ทุกเซ็นเซอร์ได้อ่านตรงเวลาพอดี
    /// เช่น ตั้ง 2 กับ 5 วินาที → timer เดินทุก 1 วินาที / ตั้ง 10 กับ 30 → ทุก 10 วินาที
    func timerSeconds(for keys: [String]) -> Int {
        let result = keys.map(seconds(for:)).reduce(0, Self.gcd)
        return result > 0 ? result : Self.defaultSeconds
    }

    /// เช่น 5 → "ทุก 5 วินาที", 120 → "ทุก 2 นาที"
    static func label(_ seconds: Int) -> String {
        seconds >= 60 && seconds % 60 == 0
            ? L("ทุก \(seconds / 60) นาที", "Every \(seconds / 60) min")
            : L("ทุก \(seconds) วินาที", "Every \(seconds) s")
    }

    private static func gcd(_ a: Int, _ b: Int) -> Int {
        b == 0 ? a : gcd(b, a % b)
    }
}
