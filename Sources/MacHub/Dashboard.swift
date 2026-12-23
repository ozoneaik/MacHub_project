import AppKit
import SwiftUI

// MARK: - ข้อมูล

/// ค่าที่ dashboard แสดง — AppDelegate ส่งค่าใหม่ให้ทุก 2 วินาทีแม้ popover ปิดอยู่ (กราฟจะได้มีข้อมูลย้อนหลังเสมอ)
/// แต่สั่ง SwiftUI วาดใหม่เฉพาะตอน popover เปิดอยู่
@MainActor
final class DashboardModel: ObservableObject {
    /// เก็บอุณหภูมิจุดที่ร้อนที่สุดย้อนหลังกี่ค่า (30 × 2 วินาที = 1 นาที)
    static let historyLength = 30
    /// เช่น "1 นาทีล่าสุด" (คำนวณจากจำนวนค่า × รอบอ่าน)
    static var historyLabel: String {
        let minutes = Int(Double(historyLength) * AppConstants.refreshInterval / 60)
        return L("\(minutes) นาทีล่าสุด", "Last \(minutes) min")
    }

    let battery: BatteryManager
    let keyboard: KeyboardInterceptor
    private(set) var snapshot: SystemMonitor.Snapshot?
    private(set) var history: [Double] = []

    /// popover เปิดอยู่ไหม — เปิดแล้ววาดด้วยค่าล่าสุดทันที / ปิดแล้ววาดอีกครั้งให้ส่วนที่อ่านค่าเองหยุดอ่าน
    var isVisible = false {
        willSet { if newValue != isVisible { objectWillChange.send() } }
    }

    init(battery: BatteryManager, keyboard: KeyboardInterceptor) {
        self.battery = battery
        self.keyboard = keyboard
    }

    /// addToHistory = false → อัปเดตตัวเลขอย่างเดียว ไม่เพิ่มจุดในกราฟ (กราฟยังเป็นจุดละ 2 วินาทีเท่าเดิม)
    func update(_ snapshot: SystemMonitor.Snapshot, addToHistory: Bool = true) {
        if isVisible { objectWillChange.send() }
        self.snapshot = snapshot
        guard addToHistory, let value = snapshot.hottest?.value else { return }
        history.append(value)
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }
    }
}

/// สิ่งที่ปุ่มใน dashboard สั่ง (AppDelegate ปิด popover ให้ก่อนทุกครั้ง)
enum DashboardAction {
    case openClipboard, pickColor, startCleaningLock, showShortcuts, openCleaner
    case openSettings(SettingsSection?)
    case showAbout, quit
}

typealias DashboardPerform = @MainActor (DashboardAction) -> Void

// MARK: - หน้าหลัก (ธีม iOS 6)

struct DashboardView: View {
    @ObservedObject var model: DashboardModel
    let perform: DashboardPerform
    @ObservedObject private var settings = AppSettings.shared
    @State private var showingSensors = false

    var body: some View {
        VStack(spacing: 0) {
            navigationBar
            content.padding(10)
        }
        .frame(width: 340)
        .background(PinstripeBackground())
        .environment(\.colorScheme, .light)  // ธีม iOS 6 มีแต่โหมดสว่าง
        .onDisappear { showingSensors = false }  // เปิดใหม่เริ่มที่หน้าหลักเสมอ
    }

    /// หน้าเซ็นเซอร์ต้องมีข้อมูลก่อนถึงจะเปิดได้
    private var isShowingSensors: Bool { showingSensors && model.snapshot != nil }

    @ViewBuilder
    private var navigationBar: some View {
        if isShowingSensors {
            ClassicNavBar(title: L("เซ็นเซอร์ทั้งหมด", "All sensors")) {
                Button(L("กลับ", "Back")) { showingSensors = false }
                    .buttonStyle(ClassicBarButtonStyle(isBack: true))
                    .keyboardShortcut(.cancelAction)
            } trailing: {
                EmptyView()
            }
        } else {
            ClassicNavBar(title: "MacHub") {
                Button { perform(.openSettings(nil)) } label: { Image(systemName: "gearshape.fill") }
                    .buttonStyle(ClassicBarButtonStyle())
                    .keyboardShortcut(",")
                    .accessibilityLabel(L("ตั้งค่า", "Settings"))
            } trailing: {
                Button(L("ออก", "Quit")) { perform(.quit) }
                    .buttonStyle(ClassicBarButtonStyle())
                    .keyboardShortcut("q")
                    .accessibilityLabel(L("ออกจาก MacHub", "Quit MacHub"))
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if isShowingSensors, let snapshot = model.snapshot {
            SensorListView(snapshot: snapshot)
        } else {
            overview
        }
    }

    private var overview: some View {
        VStack(spacing: 14) {
            AccessibilityBanner(keyboard: model.keyboard) { perform(.openSettings(.general)) }
            TemperatureSection(snapshot: model.snapshot, history: model.history) { showingSensors = true }
            if let snapshot = model.snapshot {
                SystemSection(snapshot: snapshot, battery: model.battery,
                              showBattery: settings.showBatteryInDashboard)
            }
            if settings.topMemoryCount > 0 {
                TopMemorySection(count: settings.topMemoryCount, isActive: model.isVisible)
            }
            QuickActions(perform: perform)
            Button(L("สร้างโดย ozoneaik", "Made by ozoneaik")) { perform(.showAbout) }
                .buttonStyle(.plain)
                .font(Classic.font(11, bold: true))
                .foregroundStyle(LinearGradient.brand)
        }
    }
}

// MARK: - กล่องข้อมูล

/// อุณหภูมิ: จุดที่ร้อนที่สุด + CPU/GPU + ปุ่มไปหน้าเซ็นเซอร์ทั้งหมด
private struct TemperatureSection: View {
    let snapshot: SystemMonitor.Snapshot?
    let history: [Double]
    let showSensors: () -> Void

    var body: some View {
        let sensorCount = snapshot?.sensors.count ?? 0
        ClassicSection(header: L("อุณหภูมิ", "Temperature")) {
            HottestRow(sensor: snapshot?.hottest, history: history)
            ForEach(snapshot?.mainGroups ?? [], id: \.label) { group in
                ClassicDivider()
                GroupRow(group: group)
            }
            ClassicDivider()
            Button(action: showSensors) {
                HStack {
                    Text(L("เซ็นเซอร์ทั้งหมด", "All sensors"))
                    Spacer()
                    Text("\(sensorCount)").classicValue()
                    ClassicChevron()
                }
            }
            .buttonStyle(ClassicRowButtonStyle())
            .disabled(sensorCount == 0)
        }
    }
}

/// ตัวเลขใหญ่ + กราฟ 1 นาทีล่าสุด
private struct HottestRow: View {
    let sensor: TemperatureSensor?
    let history: [Double]

    var body: some View {
        let heat = HeatLevel(celsius: sensor?.value)
        HStack(spacing: 10) {
            ClassicIcon(symbol: heat.symbolName, color: heat.color)
            VStack(alignment: .leading, spacing: 1) {
                Text(sensor?.value.celsiusText(decimals: 0) ?? "--°C")
                    .font(Classic.font(26, bold: true))
                    .monospacedDigit()
                    .foregroundStyle(heat.textColor)
                Text(sensor?.name ?? L("อ่านไม่ได้", "Unavailable"))
                    .font(Classic.font(11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 2) {
                Sparkline(values: history, color: heat.color)
                    .frame(width: 110, height: 32)
                    .accessibilityLabel(L("กราฟอุณหภูมิ", "Temperature chart, ") + DashboardModel.historyLabel)
                Text(DashboardModel.historyLabel).font(Classic.font(10)).foregroundStyle(.secondary)
            }
        }
        .classicRow(minHeight: 60)
    }
}

/// CPU / GPU: ค่าเฉลี่ย + สูงสุด
private struct GroupRow: View {
    let group: SystemMonitor.Snapshot.GroupSummary

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(group.label)
                Spacer()
                Text(L("เฉลี่ย", "Avg") + " \(group.average.celsiusText()) · " + L("สูงสุด", "Max")
                     + " \(group.hottest.value.celsiusText(decimals: 0, unit: "°"))")
                    .classicValue()
            }
            ClassicMeter(fraction: group.average / 100, tint: HeatLevel(celsius: group.hottest.value).color)
        }
        .classicRow(minHeight: 52)
    }
}

/// RAM + แบต (อุณหภูมิอื่นๆ เช่น แบต/SSD อยู่ใต้กล่อง)
private struct SystemSection: View {
    let snapshot: SystemMonitor.Snapshot
    let battery: BatteryManager
    let showBattery: Bool

    var body: some View {
        ClassicSection(header: L("ระบบ", "System"), footer: otherTemperatures) {
            VStack(spacing: 6) {
                HStack {
                    Text("RAM")
                    Spacer()
                    Text(String(format: "%.1f / %.0f GB · %.0f%%",
                                snapshot.ramUsedGB, snapshot.ramTotalGB, snapshot.ramFraction * 100))
                        .classicValue()
                }
                ClassicMeter(fraction: snapshot.ramFraction, tint: .purple)
            }
            .classicRow(minHeight: 52)
            if showBattery {
                ClassicDivider()
                BatteryRow(battery: battery)
            }
        }
    }

    /// nil = ไม่มี → ไม่แสดงข้อความใต้กล่อง
    private var otherTemperatures: String? {
        let others = snapshot.otherTemperatures
        guard !others.isEmpty else { return nil }
        return others.map { "\($0.label) \($0.sensor.value.celsiusText(decimals: 0))" }.joined(separator: " · ")
    }
}

private struct BatteryRow: View {
    @ObservedObject var battery: BatteryManager

    var body: some View {
        if let status = battery.freshStatus {
            VStack(spacing: 6) {
                HStack {
                    Text(L("แบต", "Battery") + " \(status.percent)%")
                    Spacer()
                    Text(battery.chargeState(status)).classicValue()
                }
                ClassicMeter(fraction: Double(status.percent) / 100, tint: .green,
                             marker: battery.config.isLimitOn ? Double(battery.config.limit) / 100 : nil)
            }
            .classicRow(minHeight: 52)
        } else {
            Text(battery.statusLine)  // ยังไม่ติดตั้ง / ตัวช่วยไม่ตอบ
                .font(Classic.font(12))
                .foregroundStyle(.secondary)
                .classicRow()
        }
    }
}

// MARK: - ปุ่มลัด (ไอคอนแบบหน้า Home ของ iOS 6)

/// ปุ่มลัด (ซ่อนฟีเจอร์ที่ปิดในหน้าตั้งค่า)
private struct QuickActions: View {
    let perform: DashboardPerform
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        let items = [
            QuickAction(section: .clipboard, title: "Clipboard", detail: HotKeyAction.clipboard.displayText,
                        action: .openClipboard),
            QuickAction(section: .colorPicker, title: L("เลือกสี", "Color"), detail: HotKeyAction.colorPicker.displayText,
                        action: .pickColor),
            QuickAction(section: .cleaningLock, title: L("ล็อกคีย์บอร์ด", "Key lock"),
                        detail: AppSettings.durationText(settings.cleaningLockDuration), action: .startCleaningLock),
            QuickAction(section: .macShortcuts, title: L("คีย์ลัด Mac", "Shortcuts"), detail: HotKeyAction.shortcuts.displayText,
                        action: .showShortcuts),
            QuickAction(section: .cleaner, title: L("ล้างเครื่อง", "Clean"), detail: L("สแกนดิสก์", "Scan disk"),
                        action: .openCleaner),
        ].filter { $0.section.map { settings.isEnabled($0) } ?? true }

        if !items.isEmpty {
            VStack(spacing: 8) {
                ClassicHeader(title: L("เครื่องมือ", "Tools"))
                HStack(alignment: .top, spacing: 4) {
                    ForEach(items, id: \.title) { item in
                        QuickActionButton(item: item) { perform(item.action) }
                    }
                }
            }
        }
    }
}

private struct QuickAction {
    let icon: String
    let color: Color
    let title: String
    let detail: String
    let action: DashboardAction
    /// หมวดในหน้าตั้งค่า (ปิดหมวดนี้ = ซ่อนปุ่ม) nil = แสดงเสมอ
    var section: SettingsSection?

    /// ปุ่มของฟีเจอร์ที่มีหน้าตั้งค่า → ใช้ไอคอน/สีของหมวดนั้น
    init(section: SettingsSection, title: String, detail: String, action: DashboardAction) {
        self.init(icon: section.icon, color: section.color, title: title, detail: detail, action: action)
        self.section = section
    }

    init(icon: String, color: Color, title: String, detail: String, action: DashboardAction) {
        self.icon = icon
        self.color = color
        self.title = title
        self.detail = detail
        self.action = action
    }
}

private struct QuickActionButton: View {
    let item: QuickAction
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            VStack(spacing: 3) {
                ClassicIcon(symbol: item.icon, color: item.color, size: 44)
                    .padding(.bottom, 2)
                Text(item.title)
                    .font(Classic.font(11, bold: true))
                    .foregroundStyle(Classic.headerText)
                    .embossed()
                Text(item.detail)
                    .font(Classic.font(10))
                    .foregroundStyle(Classic.headerText.opacity(0.8))
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// แสดงเฉพาะตอนยังไม่ได้สิทธิ์ (หายเองทันทีที่ได้) — กล่องเหลืองแบบแถบแจ้งเตือนของ iOS 6
private struct AccessibilityBanner: View {
    @ObservedObject var keyboard: KeyboardInterceptor
    let open: () -> Void

    var body: some View {
        if !keyboard.isRunning {
            let shape = RoundedRectangle(cornerRadius: 9)
            Button(action: open) {
                Label(L("ยังไม่ได้สิทธิ์ Accessibility — คีย์ลัดยังใช้ไม่ได้", "No Accessibility permission — shortcuts won't work yet"), systemImage: "exclamationmark.triangle.fill")
                    .font(Classic.font(12, bold: true))
                    .foregroundStyle(Color(hex: 0x6B4A00))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Classic.vertical(0xFFF6C4, 0xF8E27A), in: shape)
                    .overlay(shape.strokeBorder(Color(hex: 0xC9A53A)))
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - หน้าเซ็นเซอร์ทั้งหมด

private struct SensorListView: View {
    let snapshot: SystemMonitor.Snapshot

    var body: some View {
        let hottestKey = snapshot.hottest?.key
        ScrollView {
            ClassicSection {
                ForEach(Array(snapshot.sensors.enumerated()), id: \.element.key) { index, sensor in
                    if index > 0 { ClassicDivider() }
                    SensorRow(sensor: sensor, isHottest: sensor.key == hottestKey)
                }
            }
            .padding(.vertical, 2)
        }
        .frame(maxHeight: 420)
    }
}

private struct SensorRow: View {
    let sensor: TemperatureSensor
    let isHottest: Bool

    var body: some View {
        let heat = HeatLevel(celsius: sensor.value)
        HStack(spacing: 6) {
            if isHottest {
                Image(systemName: HeatLevel.hot.symbolName).foregroundStyle(HeatLevel.hot.color)
            }
            Text(sensor.name).lineLimit(1)
            Spacer()
            Text(sensor.value.celsiusText())
                .font(Classic.font(13))
                .monospacedDigit()
                .foregroundStyle(heat == .normal ? Classic.detailText : heat.color)
        }
        .font(Classic.font(13, bold: true))
        .classicRow(minHeight: 34)
    }
}

// MARK: - ชิ้นส่วนเล็กๆ

/// กราฟเส้นเล็กๆ (ขยายช่วงให้เห็นการขึ้นลงชัด) ค่าล่าสุดอยู่ขวาสุดเสมอ แม้ข้อมูลยังไม่ครบ
private struct Sparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let low = (values.min() ?? 0) - 2
            let high = (values.max() ?? 1) + 2
            let step = geometry.size.width / CGFloat(max(DashboardModel.historyLength - 1, 1))
            let start = geometry.size.width - CGFloat(values.count - 1) * step
            let points = values.enumerated().map { index, value in
                CGPoint(x: start + CGFloat(index) * step,
                        y: geometry.size.height * (1 - CGFloat((value - low) / (high - low))))
            }
            Path { $0.addLines(points) }
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }
}
