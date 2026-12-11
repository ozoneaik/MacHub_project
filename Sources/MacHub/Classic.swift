import SwiftUI

// MARK: - ธีม iOS 6 (classic)
// ชิ้นส่วนหน้าตาแบบ iOS 6 ที่ใช้ร่วมกันทั้ง dashboard (popover) และหน้าตั้งค่า
// ธีมนี้เป็นโหมดสว่างอย่างเดียว (iOS 6 ไม่มีโหมดมืด) → หน้าต่างที่ใช้ต้องบังคับ .light

/// สี / ฟอนต์ / gradient ของธีม (ค่าสีเลียนแบบ UIKit ยุค iOS 6)
enum Classic {
    // พื้นลายทางแนวตั้ง (หน้า Settings ของ iOS 6)
    static let pinstripeBase = Color(hex: 0xC5CCD4)
    static let pinstripeLine = Color(hex: 0xCBD2D8)

    // ตัวหนังสือ
    static let headerText = Color(hex: 0x4C566C)  // หัวข้อ/คำอธิบายบนพื้นลายทาง
    static let detailText = Color(hex: 0x385487)  // ค่าทางขวาของแถว (สีน้ำเงินเข้ม)
    static let chevron = Color(hex: 0x7F7F7F)

    // เส้นขอบ
    static let groupBorder = Color(hex: 0xA9ABAE)
    static let rowDivider = Color(hex: 0xE0E0E0)
    static let navBorder = Color(hex: 0x2D3642)
    static let navHighlight = Color(hex: 0xCDD5DF)

    /// แถบด้านบน (navigation bar สีฟ้าเทา มันวาว)
    static let navGradient = glossy(0xB0BCCD, 0x889BB3, 0x8195AF, 0x6D84A2)
    /// ปุ่มบน navigation bar
    static let barButtonGradient = glossy(0x90A4C1, 0x5F7EA8, 0x55759F, 0x4A6C9B)
    /// แถวที่ถูกเลือก / กำลังกด (ฟ้าสด)
    static let selectionGradient = vertical(0x058CF5, 0x015FE6)
    /// ปุ่มขาวธรรมดา / ปุ่มแดง (ลบ)
    static let buttonGradient = vertical(0xFFFFFF, 0xE4E4E4)
    static let destructiveGradient = glossy(0xF08A8A, 0xDA3B3B, 0xCC1F1F, 0xB81414)
    /// สวิตช์ ON (ฟ้า) / OFF (เทา) / ปุ่มกลม
    static let switchOnGradient = vertical(0x0A62D3, 0x3F97F6)
    static let switchOffGradient = vertical(0xE2E2E2, 0xFDFDFD)
    static let knobGradient = vertical(0xCFCFCF, 0xFCFCFC)
    /// รางของแถบ meter / slider
    static let trackGradient = vertical(0xB5B5B5, 0xE8E8E8)

    /// ประกายแสงครึ่งบน (วางทับไอคอน / แถบสี ให้ดูนูนมันวาว)
    static let gloss = LinearGradient(stops: [
        .init(color: .white.opacity(0.55), location: 0),
        .init(color: .white.opacity(0.15), location: 0.5),
        .init(color: .clear, location: 0.5),
    ], startPoint: .top, endPoint: .bottom)

    /// ฟอนต์ Helvetica Neue แบบ iOS 6 (ตัวไทยไม่มีในฟอนต์นี้ ระบบจะใช้ฟอนต์ไทยแทนให้เอง)
    static func font(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "HelveticaNeue-Bold" : "HelveticaNeue", size: size)
    }

    /// ไล่สีบน → ล่าง
    static func vertical(_ top: UInt32, _ bottom: UInt32) -> LinearGradient {
        LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .top, endPoint: .bottom)
    }

    /// ไล่สีแบบมันวาว: ครึ่งบนสว่าง ครึ่งล่างเข้ม ตัดกันตรงกลาง
    static func glossy(_ top: UInt32, _ middleTop: UInt32, _ middleBottom: UInt32, _ bottom: UInt32) -> LinearGradient {
        LinearGradient(stops: [
            .init(color: Color(hex: top), location: 0),
            .init(color: Color(hex: middleTop), location: 0.5),
            .init(color: Color(hex: middleBottom), location: 0.5),
            .init(color: Color(hex: bottom), location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }
}

extension Color {
    /// สีจากเลขฐาน 16 เช่น Color(hex: 0xC5CCD4)
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension View {
    /// ตัวหนังสือนูน (เงาขาวด้านล่าง) — หัวข้อบนพื้นลายทาง
    func embossed() -> some View {
        shadow(color: .white.opacity(0.9), radius: 0, x: 0, y: 1)
    }

    /// ตัวหนังสือจม (เงาดำด้านบน) — ตัวหนังสือสีขาวบนแถบ/ปุ่ม
    func engraved() -> some View {
        shadow(color: .black.opacity(0.45), radius: 0, x: 0, y: -1)
    }

    /// หนึ่งแถวในกล่อง ClassicSection (เว้นขอบ + ตัวหนาแบบ iOS 6)
    func classicRow(minHeight: CGFloat = 40) -> some View {
        padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .font(Classic.font(14, bold: true))
    }

    /// ค่าทางขวาของแถว (ตัวบาง สีน้ำเงินเข้ม)
    func classicValue() -> some View {
        font(Classic.font(13))
            .foregroundStyle(Classic.detailText)
            .monospacedDigit()
            .lineLimit(1)
    }
}

// MARK: - พื้นหลัง + แถบด้านบน

/// พื้นลายทางแนวตั้งสีฟ้าเทา
struct PinstripeBackground: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Classic.pinstripeBase))
            for x in stride(from: 5.0, to: size.width, by: 7) {
                context.fill(Path(CGRect(x: x, y: 0, width: 2, height: size.height)),
                             with: .color(Classic.pinstripeLine))
            }
        }
    }
}

/// navigation bar: ชื่อตรงกลาง ปุ่มซ้าย/ขวา (ไม่มีปุ่มก็ใช้ init(title:))
struct ClassicNavBar<Leading: View, Trailing: View>: View {
    let title: String
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ZStack {
            Text(title)
                .font(Classic.font(18, bold: true))
                .foregroundStyle(.white)
                .engraved()
                .lineLimit(1)
                .padding(.horizontal, 80)  // กันชนปุ่มซ้าย/ขวา
            HStack {
                leading
                Spacer()
                trailing
            }
            .padding(.horizontal, 7)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .background(Classic.navGradient)
        .overlay(alignment: .top) { Classic.navHighlight.frame(height: 1) }
        .overlay(alignment: .bottom) { Classic.navBorder.frame(height: 1) }
    }
}

extension ClassicNavBar where Leading == EmptyView, Trailing == EmptyView {
    init(title: String) {
        self.init(title: title, leading: { EmptyView() }, trailing: { EmptyView() })
    }
}

/// ปุ่มบน navigation bar (isBack = ปุ่ม "กลับ" หัวแหลมด้านซ้าย)
struct ClassicBarButtonStyle: ButtonStyle {
    var isBack = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = BarButtonShape(pointed: isBack)
        configuration.label
            .font(Classic.font(12, bold: true))
            .foregroundStyle(.white)
            .engraved()
            .padding(.leading, isBack ? 15 : 10)
            .padding(.trailing, 10)
            .frame(minWidth: 34, minHeight: 30)
            .background(Classic.barButtonGradient, in: shape)
            .overlay(shape.stroke(Color(hex: 0x375073), lineWidth: 1))
            .overlay(configuration.isPressed ? shape.fill(Color.black.opacity(0.25)) : nil)
            .contentShape(shape)
    }
}

/// สี่เหลี่ยมมน หรือหัวแหลมด้านซ้ายแบบปุ่ม Back ของ iOS 6
struct BarButtonShape: Shape {
    var pointed: Bool

    func path(in rect: CGRect) -> Path {
        let radius: CGFloat = 5
        guard pointed else { return Path(roundedRect: rect, cornerRadius: radius) }

        let tip: CGFloat = 11  // ความยาวหัวแหลม
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX + tip, y: rect.minY))
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
                    tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: radius)
        path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
                    tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: radius)
        path.addLine(to: CGPoint(x: rect.minX + tip, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - กล่องแบบ grouped table

/// หัวข้อตัวหนาสีเทาฟ้าบนพื้นลายทาง
struct ClassicHeader: View {
    let title: String

    var body: some View {
        Text(title)
            .font(Classic.font(15, bold: true))
            .foregroundStyle(Classic.headerText)
            .embossed()
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// คำอธิบายตัวเล็กตรงกลางใต้กล่อง
struct ClassicFooter: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Classic.font(12))
            .foregroundStyle(Classic.headerText)
            .embossed()
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
    }
}

/// กล่องสีขาวมุมมน (header ด้านบน footer ด้านล่าง) — คั่นแถวด้วย ClassicDivider เอง
/// ถูก .disabled() → จางลงทั้งกล่อง
struct ClassicSection<Content: View>: View {
    var header: String?
    var footer: String?
    @ViewBuilder let content: Content
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        VStack(spacing: 6) {
            if let header { ClassicHeader(title: header) }
            VStack(spacing: 0) { content }
                .foregroundStyle(.black)
                .background(.white)
                .clipShape(shape)
                .overlay(shape.strokeBorder(Classic.groupBorder))
                .shadow(color: .white.opacity(0.8), radius: 0, x: 0, y: 1)
                .opacity(isEnabled ? 1 : 0.55)
            if let footer { ClassicFooter(text: footer) }
        }
    }
}

/// เส้นคั่นระหว่างแถว
struct ClassicDivider: View {
    var body: some View {
        Classic.rowDivider.frame(height: 1)
    }
}

/// ลูกศร › ท้ายแถวที่กดเข้าไปได้
struct ClassicChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(Classic.chevron)
    }
}

/// แถว "ชื่อ ........ ค่า"
struct ClassicValueRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).classicValue()
        }
        .classicRow()
    }
}

/// แถว "ชื่อ ........ [เมนูเลือก]"
struct ClassicPickerRow<Value: Hashable, Options: View>: View {
    let title: String
    @Binding var selection: Value
    @ViewBuilder let options: Options

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: $selection) { options }
                .labelsHidden()
                .fixedSize()
        }
        .classicRow()
    }
}

/// แถวที่กดได้ทั้งแถว: กดค้าง / ถูกเลือก → พื้นฟ้า ตัวหนังสือขาว
struct ClassicRowButtonStyle: ButtonStyle {
    var isSelected = false

    func makeBody(configuration: Configuration) -> some View {
        let highlighted = isSelected || configuration.isPressed
        configuration.label
            .classicRow()
            .foregroundStyle(highlighted ? Color.white : Color.black)
            .background { if highlighted { Classic.selectionGradient } }
            .contentShape(Rectangle())
    }
}

/// ปุ่มสี่เหลี่ยมมนสีขาวมันวาว (role .destructive = ปุ่มแดง)
struct ClassicButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let destructive = configuration.role == .destructive
        let shape = RoundedRectangle(cornerRadius: 7)
        configuration.label
            .font(Classic.font(13, bold: true))
            .foregroundStyle(destructive ? Color.white : Classic.detailText)
            .shadow(color: destructive ? .black.opacity(0.4) : .white, radius: 0, x: 0, y: destructive ? -1 : 1)
            .padding(.horizontal, 12)
            .frame(minHeight: 28)
            .background(destructive ? Classic.destructiveGradient : Classic.buttonGradient, in: shape)
            .overlay(shape.strokeBorder(destructive ? Color(hex: 0x8C1111) : Classic.groupBorder))
            .overlay(configuration.isPressed ? shape.fill(Color.black.opacity(0.15)) : nil)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(shape)
    }
}

// MARK: - สวิตช์ / แถบ / ไอคอน

/// ใช้กับ Toggle: ชื่ออยู่ซ้าย สวิตช์ ON/OFF อยู่ขวา
struct ClassicSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.label
            Spacer(minLength: 8)
            ClassicSwitch(isOn: configuration.$isOn)
        }
    }
}

/// สวิตช์ ON/OFF แบบ iOS 6 (กดแล้วปุ่มกลมเลื่อนไปอีกฝั่ง)
struct ClassicSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.15)) { isOn.toggle() }
        } label: {
            ZStack {
                Capsule().fill(isOn ? Classic.switchOnGradient : Classic.switchOffGradient)
                Text(isOn ? "ON" : "OFF")
                    .font(Classic.font(15, bold: true))
                    .foregroundStyle(isOn ? Color.white : Classic.chevron)
                    .frame(maxWidth: .infinity, alignment: isOn ? .leading : .trailing)
                    .padding(.horizontal, 12)
                knob.frame(maxWidth: .infinity, alignment: isOn ? .trailing : .leading)
            }
            .frame(width: 77, height: 27)
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(isOn ? Color(hex: 0x21579C) : Color(hex: 0x9C9C9C)))
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOn ? L("เปิด", "On") : L("ปิด", "Off"))
    }

    private var knob: some View {
        Circle()
            .fill(Classic.knobGradient)
            .overlay(Circle().strokeBorder(Color(hex: 0xA3A3A3)))
            .frame(width: 27, height: 27)
    }
}

/// แถบสัดส่วน 0...1 แบบมันวาว (marker = เส้นบอกจุด เช่น limit การชาร์จ)
struct ClassicMeter: View {
    let fraction: Double
    var tint: Color = Color(hex: 0x2F80E7)
    var marker: Double?

    private let height: CGFloat = 9

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let clamped = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Classic.trackGradient)
                    .overlay(Capsule().strokeBorder(Color.black.opacity(0.25)))
                if clamped > 0 {
                    Capsule().fill(tint)
                        .overlay(Classic.gloss.clipShape(Capsule()))
                        .overlay(Capsule().strokeBorder(Color.black.opacity(0.2)))
                        .frame(width: max(height, width * clamped))
                }
                if let marker {
                    RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.75))
                        .frame(width: 2, height: height + 6)
                        .offset(x: width * marker - 1)
                }
            }
        }
        .frame(height: height)
    }
}

/// slider แบบ iOS 6 (รางมันวาว + ปุ่มกลม) — editingChanged(false) ตอนปล่อยเมาส์
struct ClassicSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var editingChanged: (Bool) -> Void = { _ in }

    private let knobSize: CGFloat = 24

    var body: some View {
        GeometryReader { geometry in
            let track = max(geometry.size.width - knobSize, 1)
            ZStack(alignment: .leading) {
                ClassicMeter(fraction: fraction).padding(.horizontal, knobSize / 2)
                knob.offset(x: track * fraction)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    editingChanged(true)
                    value = snappedValue(atX: drag.location.x - knobSize / 2, track: track)
                }
                .onEnded { _ in editingChanged(false) })
        }
        .frame(height: knobSize)
        .accessibilityRepresentation {
            Slider(value: $value, in: range, step: step, onEditingChanged: editingChanged)
        }
    }

    /// ตำแหน่งปัจจุบัน 0...1
    private var fraction: Double {
        (value - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    /// ตำแหน่งเมาส์ → ค่า (ปัดตาม step และไม่หลุดช่วง)
    private func snappedValue(atX x: CGFloat, track: CGFloat) -> Double {
        let position = min(max(Double(x / track), 0), 1)
        let raw = range.lowerBound + position * (range.upperBound - range.lowerBound)
        let snapped = (raw / step).rounded() * step
        return min(max(snapped, range.lowerBound), range.upperBound)
    }

    private var knob: some View {
        Circle()
            .fill(Classic.knobGradient)
            .overlay(Circle().strokeBorder(Color(hex: 0xA3A3A3)))
            .shadow(color: .black.opacity(0.3), radius: 1, x: 0, y: 1)
            .frame(width: knobSize, height: knobSize)
    }
}

/// ไอคอนสี่เหลี่ยมมนมันวาวแบบไอคอนใน Settings / หน้า Home ของ iOS 6
struct ClassicIcon: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 29

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(.white)
            .engraved()
            .frame(width: size, height: size)
            .background(color.gradient, in: shape)
            .overlay(Classic.gloss.clipShape(shape))
            .overlay(shape.strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.35), radius: 1, x: 0, y: 1)
    }
}

// MARK: - ช่องติ๊ก / ปุ่มใหญ่ (ใช้ในหน้าล้างเครื่อง)

extension Classic {
    /// ปุ่มหลักขนาดใหญ่ (ฟ้ามันวาว)
    static let largeButtonGradient = glossy(0x4FA8FA, 0x1A7CF0, 0x0866DD, 0x0A57C2)
}

/// สถานะช่องติ๊ก: ติ๊ก / ไม่ติ๊ก / ติ๊กบางส่วน (ขีด −)
enum CheckState {
    case on, off, mixed
}

/// ช่องติ๊กสี่เหลี่ยม (ติ๊กแล้วพื้นฟ้ามันวาว)
struct ClassicCheckbox: View {
    let state: CheckState
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4)
        let checked = state != .off
        Button(action: action) {
            ZStack {
                shape.fill(checked ? Classic.selectionGradient : Classic.buttonGradient)
                shape.strokeBorder(checked ? Color(hex: 0x1B5FBF) : Classic.groupBorder)
                if checked {
                    Image(systemName: state == .on ? "checkmark" : "minus")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 18, height: 18)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityValue(state == .on ? L("เลือกแล้ว", "Selected")
                            : state == .off ? L("ไม่ได้เลือก", "Not selected") : L("เลือกบางส่วน", "Partly selected"))
    }
}

/// ปุ่มใหญ่เต็มความกว้าง: prominent = ฟ้ามันวาว (ปุ่มหลัก) / ไม่ใช่ = ขาว
struct ClassicLargeButtonStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        configuration.label
            .font(Classic.font(17, bold: true))
            .foregroundStyle(prominent ? Color.white : Classic.headerText)
            .shadow(color: prominent ? .black.opacity(0.4) : .white, radius: 0, x: 0, y: prominent ? -1 : 1)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(prominent ? Classic.largeButtonGradient : Classic.buttonGradient, in: shape)
            .overlay(shape.strokeBorder(prominent ? Color(hex: 0x0A3E8C) : Classic.groupBorder))
            .overlay(configuration.isPressed ? shape.fill(Color.black.opacity(0.15)) : nil)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(shape)
    }
}
