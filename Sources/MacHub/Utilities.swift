import AppKit
import SwiftUI

/// ค่าคงที่ที่ใช้หลายที่ (โค้ด + ข้อความในหน้าตั้งค่า) → แก้ที่นี่ที่เดียว
enum AppConstants {
    /// อ่านอุณหภูมิ/RAM ทุกกี่วินาที
    static let refreshInterval: TimeInterval = 2
    /// ร้อนถึงเท่านี้ → ตัวเลขบน status bar เป็นสีส้ม
    static let warmThreshold = 70.0
    /// ร้อนถึงเท่านี้ → status bar เป็นพื้นแดง + เปลวไฟ
    static let hotThreshold = 85.0
    /// ช่วงอุณหภูมิที่ถือว่าอ่านได้จริง (นอกช่วงนี้ = เซ็นเซอร์เสีย/ค่าขยะ)
    static func isValidCelsius(_ value: Double) -> Bool { value > 5 && value < 130 }
}

/// ระดับความร้อน (ตามเกณฑ์ใน AppConstants) — ใช้กำหนดสีและไอคอน
enum HeatLevel {
    case normal, warm, hot

    /// ยังอ่านค่าไม่ได้ = ปกติ
    init(celsius: Double?) {
        guard let celsius else { self = .normal; return }
        switch celsius {
        case AppConstants.hotThreshold...: self = .hot
        case AppConstants.warmThreshold...: self = .warm
        default: self = .normal
        }
    }

    /// ชื่อ SF Symbol
    var symbolName: String { self == .hot ? "flame.fill" : "thermometer.medium" }

    /// สีประจำระดับ (status bar กับ dashboard ใช้ชุดเดียวกัน)
    var color: Color {
        switch self {
        case .normal: .blue
        case .warm: .orange
        case .hot: .red
        }
    }

    /// สีตัวเลข: ปกติใช้สีตัวอักษรธรรมดา (สีฟ้าดูเหมือนลิงก์) อุ่น/ร้อนใช้สีเตือน
    var textColor: Color { self == .normal ? .primary : color }
}

extension LinearGradient {
    /// สีไล่ประจำแอป (ชมพู → ม่วง → ฟ้า) ใช้กับชื่อผู้สร้าง
    static let brand = LinearGradient(colors: [.pink, .purple, .teal], startPoint: .leading, endPoint: .trailing)
}

extension View {
    /// พื้นหลังการ์ดสี่เหลี่ยมมน ใช้สีของระบบ (รองรับโหมดมืด/สว่าง)
    func cardBackground() -> some View {
        background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
    }
}

extension Double {
    /// เช่น 45.26 → "45.3°C" (status bar ใช้ unit "°" ให้แคบลง)
    func celsiusText(decimals: Int = 1, unit: String = "°C") -> String {
        String(format: "%.\(decimals)f", self) + unit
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

    /// ชื่อหน้าต่าง (ถามใหม่ทุกครั้งที่เปิด → เปลี่ยนภาษาแล้วชื่อเปลี่ยนตาม)
    private let title: () -> String

    init<Content: View>(title: @escaping @autoclosure () -> String, size: CGSize, style: NSWindow.StyleMask,
                        configure: @escaping (NSWindow) -> Void = { _ in },
                        content: @escaping () -> Content) {
        self.title = title
        makeWindow = {
            let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: style,
                                  backing: .buffered, defer: false)
            window.title = title()
            window.isReleasedWhenClosed = false
            configure(window)
            let hostingView = NSHostingView(rootView: content().refreshesOnLanguageChange())
            // ให้ SwiftUI กำหนดแค่ "ขนาดเล็กสุด" ของหน้าต่าง ส่วนขนาดจริงใช้ size ด้านบน / ผู้ใช้ลากเอง
            // (ค่าเริ่มต้นจะยืดหน้าต่างตามขนาดที่เนื้อหาอยากได้ → รายการยาวๆ เช่นผลสแกนหลายพันไฟล์
            //  ทำให้หน้าต่างสูงเกินจอ แถบปุ่มด้านล่างตกขอบหายไป)
            hostingView.sizingOptions = [.minSize]
            window.contentView = hostingView
            window.center()
            return window
        }
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        window.title = title()
        fitToScreen(window)
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// ใหญ่เกินจอ (จอเล็ก / เคยถูกขยายค้างไว้) → ย่อและเลื่อนให้อยู่ในพื้นที่ที่ไม่โดน menu bar กับ Dock บัง
    private func fitToScreen(_ window: NSWindow) {
        guard let visible = (window.screen ?? NSScreen.main)?.visibleFrame else { return }
        var frame = window.frame
        frame.size.width = min(frame.width, visible.width)
        frame.size.height = min(frame.height, visible.height)
        frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
        if frame != window.frame { window.setFrame(frame, display: true) }
    }
}
