import AppKit

/// วาดไอคอน + ตัวเลขบน status bar เป็นรูปเดียว
/// - เปิดทั้งอุณหภูมิและ RAM → 2 บรรทัดซ้อนกัน (`48°` บน, `9.4G` ล่าง) เปิดอย่างเดียว → บรรทัดเดียว
/// - สีบอกความร้อน: ปกติ = สีระบบ, อุ่น = ส้ม, ร้อน = พื้นแดง + เปลวไฟ (ความกว้างเท่าเดิมทุกระดับ)
/// - โหมดกะทัดรัด: ไม่วาดไอคอน เหลือแค่ตัวเลข → ประหยัดที่บน menu bar (Mac ที่มีติ่ง)
@MainActor
enum StatusBarRenderer {
    /// สิ่งที่จะแสดง (จัดรูปแบบแล้ว) — เทียบกับรอบก่อนได้ วาดใหม่เฉพาะตอนเปลี่ยน
    struct Content: Equatable {
        let temperature: String?  // เช่น "48°" (nil = ไม่แสดง)
        let ram: String?          // เช่น "9.4G" (nil = ไม่แสดง)
        let heat: HeatLevel
        let showIcon: Bool

        /// celsius = nil → ยังอ่านไม่ได้ (แสดง "--°") · ramUsedGB = nil → ไม่แสดง RAM
        /// compact = true → ซ่อนไอคอน (แต่ถ้าปิดตัวเลขทั้งคู่ ยังต้องมีไอคอน ไม่งั้น status bar ว่างเปล่า)
        init(showTemperature: Bool, celsius: Double?, ramUsedGB: Double?, compact: Bool) {
            temperature = showTemperature ? celsius?.celsiusText(decimals: 0, unit: "°") ?? "--°" : nil
            ram = ramUsedGB.map { String(format: "%.1fG", $0) }
            heat = HeatLevel(celsius: celsius)
            showIcon = !compact || (temperature == nil && ram == nil)
        }

        var lines: [String] { [temperature, ram].compactMap { $0 } }
    }

    /// หน้าตาของแต่ละระดับความร้อน
    private struct Style {
        let background: NSColor?
        /// template = ระบบลงสีให้เองตามโหมดมืด/สว่าง และตอนกดเลือก
        let isTemplate: Bool
        let primary: NSColor
        let secondary: NSColor
        let symbol: NSImage?

        init(_ heat: HeatLevel, background: NSColor? = nil, isTemplate: Bool = false,
             primary: NSColor, secondary: NSColor) {
            self.background = background
            self.isTemplate = isTemplate
            self.primary = primary
            self.secondary = secondary
            let config = NSImage.SymbolConfiguration(pointSize: StatusBarRenderer.iconSize - 1, weight: .semibold)
                .applying(.init(paletteColors: [primary]))
            symbol = NSImage(systemSymbolName: heat.symbolName, accessibilityDescription: nil)?
                .withSymbolConfiguration(config)
        }
    }

    private static let styles: [HeatLevel: Style] = [
        .normal: Style(.normal, isTemplate: true, primary: .black, secondary: .black.withAlphaComponent(0.6)),
        .warm: Style(.warm, primary: NSColor(HeatLevel.warm.color), secondary: .secondaryLabelColor),
        .hot: Style(.hot, background: NSColor(HeatLevel.hot.color), primary: .black,
                    secondary: .black.withAlphaComponent(0.75)),
    ]

    nonisolated private static let iconSize: CGFloat = 11
    private static let iconGap: CGFloat = 2
    /// เว้นขอบเท่ากันทุกระดับ → พื้นแดงตอนร้อนไม่ทำให้ความกว้างเปลี่ยน
    private static let padding: CGFloat = 2
    private static let twoLineFont = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
    private static let oneLineFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)

    static func image(for content: Content) -> NSImage {
        let lines = content.lines
        let style = styles[content.heat]!
        let font = lines.count > 1 ? twoLineFont : oneLineFont
        let textWidth = lines.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        let textX = textStart(showIcon: content.showIcon, hasText: !lines.isEmpty)

        let width = ceil(textX + textWidth + padding)
        let size = CGSize(width: width, height: NSStatusBar.system.thickness)

        let image = NSImage(size: size, flipped: false) { rect in
            draw(lines, font: font, style: style, textX: textX, in: rect)
            return true
        }
        image.isTemplate = style.isTemplate
        image.accessibilityDescription = (["MacHub"] + lines).joined(separator: " ")
        return image
    }

    /// ตัวเลขเริ่มวาดที่ x เท่าไร: ไม่มีไอคอน = ชิดขอบ, มีไอคอน = ถัดจากไอคอน
    /// (มีแต่ไอคอนไม่มีตัวเลข = ไม่ต้องเว้นช่องหลังไอคอน)
    private static func textStart(showIcon: Bool, hasText: Bool) -> CGFloat {
        guard showIcon else { return padding }
        return padding + iconSize + (hasText ? iconGap : 0)
    }

    private static func draw(_ lines: [String], font: NSFont, style: Style, textX: CGFloat, in rect: CGRect) {
        if let background = style.background {
            background.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 0, dy: 1), xRadius: 4, yRadius: 4).fill()
        }

        if textX > padding, let symbol = style.symbol {  // textX > padding = มีที่ให้ไอคอน
            let origin = CGPoint(x: padding + (iconSize - symbol.size.width) / 2, y: rect.midY - symbol.size.height / 2)
            symbol.draw(in: CGRect(origin: origin, size: symbol.size))
        }

        for (index, baseline) in baselines(count: lines.count, font: font, height: rect.height).enumerated() {
            let color = index == 0 ? style.primary : style.secondary
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            (lines[index] as NSString).draw(at: CGPoint(x: textX, y: baseline + font.descender), withAttributes: attributes)
        }
    }

    /// ตำแหน่ง baseline (จากบนลงล่าง) ให้ข้อความอยู่กลางแนวตั้ง
    private static func baselines(count: Int, font: NSFont, height: CGFloat) -> [CGFloat] {
        let capHeight = font.capHeight
        switch count {
        case 0:
            return []
        case 1:
            return [((height - capHeight) / 2).rounded()]
        default:
            let lineGap: CGFloat = 3
            let bottom = ((height - capHeight * 2 - lineGap) / 2).rounded()
            return [bottom + capHeight + lineGap, bottom]
        }
    }
}
