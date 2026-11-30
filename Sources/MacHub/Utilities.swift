import AppKit
import SwiftUI

/// ค่าคงที่ที่ใช้หลายที่ (โค้ด + ข้อความในหน้าตั้งค่า) → แก้ที่นี่ที่เดียว
enum AppConstants {
    /// อ่านอุณหภูมิ/RAM ทุกกี่วินาที
    static let refreshInterval: TimeInterval = 2
    /// ร้อนถึงเท่านี้ → ไอคอนบน status bar เป็นเปลวไฟ
    static let hotThreshold = 85.0
    /// ช่วงอุณหภูมิที่ถือว่าอ่านได้จริง (นอกช่วงนี้ = เซ็นเซอร์เสีย/ค่าขยะ)
    static func isValidCelsius(_ value: Double) -> Bool { value > 5 && value < 130 }
}

/// คีย์ลัดของแอป — ใช้ทั้งตอนดักคีย์และตอนแสดงข้อความ
struct HotKey {
    let keyCode: CGKeyCode
    let modifiers: CGEventFlags
    let display: String

    private static let relevantModifiers: CGEventFlags = [.maskCommand, .maskShift, .maskAlternate, .maskControl]

    /// ต้องกดปุ่มเสริมตรงตามที่กำหนดพอดี (ไม่มีปุ่มเสริมอื่นเกิน)
    func matches(_ keyCode: CGKeyCode, _ flags: CGEventFlags) -> Bool {
        keyCode == self.keyCode && flags.intersection(Self.relevantModifiers) == modifiers
    }

    static let clipboard = HotKey(keyCode: KeyCode.v, modifiers: [.maskCommand, .maskShift], display: "⌘⇧V")
    static let colorPicker = HotKey(keyCode: KeyCode.c, modifiers: [.maskCommand, .maskAlternate], display: "⌘⌥C")
}

extension Double {
    /// เช่น 45.26 → "45.3°C"
    func celsiusText(decimals: Int = 1) -> String {
        String(format: "%.\(decimals)f°C", self)
    }
}

extension Timer {
    /// timer ซ้ำบน main thread (tolerance 10% ให้ระบบรวมรอบปลุกเครื่องได้ ประหยัดแบต)
    @discardableResult
    static func repeatingOnMain(every interval: TimeInterval, _ body: @escaping @MainActor () -> Void) -> Timer {
        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            MainActor.assumeIsolated { body() }
        }
        timer.tolerance = interval * 0.1
        return timer
    }
}

/// หน้าต่างธรรมดาที่เนื้อหาเป็น SwiftUI — เปิดครั้งแรกค่อยสร้าง ปิดแล้วเก็บไว้ใช้ใหม่
@MainActor
final class HostingWindow {
    private let makeWindow: () -> NSWindow
    private var window: NSWindow?

    init<Content: View>(title: String, size: CGSize, style: NSWindow.StyleMask,
                        configure: @escaping (NSWindow) -> Void = { _ in },
                        content: @escaping () -> Content) {
        makeWindow = {
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: style,
                                  backing: .buffered, defer: false)
            window.title = title
            window.isReleasedWhenClosed = false
            configure(window)
            window.contentView = NSHostingView(rootView: content())
            window.center()
            return window
        }
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
