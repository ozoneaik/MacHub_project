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
    static let historyLabel = "\(Int(Double(historyLength) * AppConstants.refreshInterval / 60)) นาทีล่าสุด"

    let battery: BatteryManager
    let keyboard: KeyboardInterceptor
    private(set) var snapshot: SystemMonitor.Snapshot?
    private(set) var history: [Double] = []

    /// popover เปิดอยู่ไหม — เปิดแล้ววาดด้วยค่าล่าสุดทันที
    var isVisible = false {
        willSet { if newValue { objectWillChange.send() } }
    }

    init(battery: BatteryManager, keyboard: KeyboardInterceptor) {
        self.battery = battery
        self.keyboard = keyboard
    }

    func update(_ snapshot: SystemMonitor.Snapshot) {
        if isVisible { objectWillChange.send() }
        self.snapshot = snapshot
        guard let value = snapshot.hottest?.value else { return }
        history.append(value)
        if history.count > Self.historyLength { history.removeFirst(history.count - Self.historyLength) }
    }
}

/// สิ่งที่ปุ่มใน dashboard สั่ง (AppDelegate ปิด popover ให้ก่อนทุกครั้ง)
enum DashboardAction {
    case openClipboard, pickColor, startCleaningLock, showShortcuts
    case openSettings(SettingsSection?)
    case showAbout, quit
}

typealias DashboardPerform = @MainActor (DashboardAction) -> Void

// MARK: - หน้าหลัก

struct DashboardView: View {
    @ObservedObject var model: DashboardModel
    let perform: DashboardPerform
    @ObservedObject private var settings = AppSettings.shared
    @State private var showingSensors = false

    var body: some View {
        VStack(spacing: 12) {
            if showingSensors, let snapshot = model.snapshot {
                SensorListView(snapshot: snapshot) { showingSensors = false }
            } else {
                overview
            }
        }
        .padding(14)
        .frame(width: 360)
        .onDisappear { showingSensors = false }  // เปิดใหม่เริ่มที่หน้าหลักเสมอ
    }

    @ViewBuilder
    private var overview: some View {
        AccessibilityBanner(keyboard: model.keyboard) { perform(.openSettings(.general)) }
        HottestCard(sensor: model.snapshot?.hottest, history: model.history)
        if let snapshot = model.snapshot {
            CategoryCards(groups: snapshot.mainGroups)
            MemoryAndBatteryCard(snapshot: snapshot, battery: model.battery,
                                 showBattery: settings.showBatteryInDashboard)
        }
        QuickActions(perform: perform)
        DashboardFooter(sensorCount: model.snapshot?.sensors.count ?? 0, perform: perform) {
            showingSensors = true
        }
    }
}

// MARK: - การ์ด

private struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground()
    }
}

private struct HottestCard: View {
    let sensor: TemperatureSensor?
    let history: [Double]

    var body: some View {
        let heat = HeatLevel(celsius: sensor?.value)
        Card {
            HStack {
                Label("จุดที่ร้อนที่สุด", systemImage: HeatLevel.hot.symbolName)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(DashboardModel.historyLabel).font(.caption2).foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(sensor?.value.celsiusText(decimals: 0) ?? "--°C")
                        .font(.system(size: 36, weight: .bold).monospacedDigit())
                        .foregroundStyle(heat.textColor)
                    Text(sensor?.name ?? "อ่านไม่ได้").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Sparkline(values: history, color: heat.color)
                    .frame(width: 130, height: 44)
                    .accessibilityLabel("กราฟอุณหภูมิ\(DashboardModel.historyLabel)")
            }
        }
    }
}

/// CPU / GPU: ค่าเฉลี่ย + สูงสุด
private struct CategoryCards: View {
    let groups: [SystemMonitor.Snapshot.GroupSummary]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(groups, id: \.label) { group in
                Card {
                    HStack {
                        Text(group.label)
                        Spacer()
                        Text("สูงสุด \(group.hottest.value.celsiusText(decimals: 0, unit: "°"))")
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    Text(group.average.celsiusText()).font(.title3.weight(.semibold).monospacedDigit())
                    MeterBar(fraction: group.average / 100, color: HeatLevel(celsius: group.hottest.value).color)
                }
            }
        }
    }
}

private struct MemoryAndBatteryCard: View {
    let snapshot: SystemMonitor.Snapshot
    @ObservedObject var battery: BatteryManager
    let showBattery: Bool

    var body: some View {
        Card {
            ValueRow(title: "RAM", value: String(format: "%.1f / %.0f GB · %.0f%%",
                                               snapshot.ramUsedGB, snapshot.ramTotalGB, snapshot.ramFraction * 100))
            MeterBar(fraction: snapshot.ramFraction, color: .purple)
            if showBattery {
                Divider().padding(.vertical, 2)
                batteryRows
            }
            let others = snapshot.otherTemperatures
            if !others.isEmpty {
                caption(others.map { "\($0.label) \($0.sensor.value.celsiusText(decimals: 0))" }.joined(separator: " · "))
            }
        }
    }

    @ViewBuilder
    private var batteryRows: some View {
        if let status = battery.freshStatus {
            ValueRow(title: "แบต \(status.percent)%", value: battery.chargeState(status))
            MeterBar(fraction: Double(status.percent) / 100, color: .green,
                     marker: battery.config.isLimitOn ? Double(battery.config.limit) / 100 : nil)
        } else {
            caption(battery.statusLine)  // ยังไม่ติดตั้ง / ตัวช่วยไม่ตอบ
        }
    }
}

// MARK: - ปุ่ม

/// ปุ่มลัด (ซ่อนฟีเจอร์ที่ปิดในหน้าตั้งค่า)
private struct QuickActions: View {
    let perform: DashboardPerform
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        let items = [
            QuickAction(section: .clipboard, title: "Clipboard", detail: HotKey.clipboard.display,
                        action: .openClipboard),
            QuickAction(section: .colorPicker, title: "เลือกสี", detail: HotKey.colorPicker.display,
                        action: .pickColor),
            QuickAction(section: .cleaningLock, title: "ล็อกคีย์บอร์ด",
                        detail: AppSettings.durationText(settings.cleaningLockDuration), action: .startCleaningLock),
            QuickAction(icon: "command", color: .indigo, title: "คีย์ลัด Mac", detail: HotKey.shortcuts.display,
                        action: .showShortcuts),
        ].filter { $0.section.map { settings.isEnabled($0) } ?? true }

        if !items.isEmpty {
            HStack(spacing: 8) {
                ForEach(items, id: \.title) { item in
                    QuickActionButton(item: item) { perform(item.action) }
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
            VStack(spacing: 4) {
                Image(systemName: item.icon)
                    .font(.system(size: 18))
                    .foregroundStyle(item.color)
                Text(item.title).font(.caption)
                Text(item.detail).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .cardBackground()
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

/// แสดงเฉพาะตอนยังไม่ได้สิทธิ์ (หายเองทันทีที่ได้)
private struct AccessibilityBanner: View {
    @ObservedObject var keyboard: KeyboardInterceptor
    let open: () -> Void

    var body: some View {
        if !keyboard.isRunning {
            Button(action: open) {
                Label("ยังไม่ได้สิทธิ์ Accessibility — คีย์ลัดยังใช้ไม่ได้", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(HeatLevel.warm.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(HeatLevel.warm.color)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct DashboardFooter: View {
    let sensorCount: Int
    let perform: DashboardPerform
    let showSensors: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Divider()
            HStack {
                Button { perform(.openSettings(nil)) } label: { Label("ตั้งค่า", systemImage: "gearshape") }
                    .keyboardShortcut(",")
                Spacer()
                Button(action: showSensors) {
                    Label("เซ็นเซอร์ทั้งหมด (\(sensorCount))", systemImage: "chevron.right")
                        .labelStyle(TrailingIconLabelStyle())
                }
                .disabled(sensorCount == 0)
                Spacer()
                Button { perform(.quit) } label: { Image(systemName: "power") }
                    .keyboardShortcut("q")
                    .accessibilityLabel("ออกจาก MacHub")
            }
            .buttonStyle(.borderless)
            .font(.callout)
            Button("สร้างโดย ozoneaik") { perform(.showAbout) }
                .buttonStyle(.plain)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(LinearGradient.brand)
        }
    }
}

// MARK: - หน้าเซ็นเซอร์ทั้งหมด

private struct SensorListView: View {
    let snapshot: SystemMonitor.Snapshot
    let back: () -> Void

    var body: some View {
        let hottestKey = snapshot.hottest?.key
        HStack {
            Button(action: back) { Label("กลับ", systemImage: "chevron.left") }
                .buttonStyle(.borderless)
                .keyboardShortcut(.cancelAction)
            Spacer()
            Text("เซ็นเซอร์ทั้งหมด").font(.headline)
            Spacer()
        }
        ScrollView {
            VStack(spacing: 0) {
                ForEach(snapshot.sensors, id: \.key) { sensor in
                    SensorRow(sensor: sensor, isHottest: sensor.key == hottestKey)
                    Divider()
                }
            }
        }
        .frame(maxHeight: 420)
    }
}

private struct SensorRow: View {
    let sensor: TemperatureSensor
    let isHottest: Bool

    var body: some View {
        HStack {
            if isHottest {
                Image(systemName: HeatLevel.hot.symbolName).foregroundStyle(HeatLevel.hot.color)
            }
            Text(sensor.name)
            Spacer()
            Text(sensor.value.celsiusText()).monospacedDigit()
                .foregroundStyle(HeatLevel(celsius: sensor.value).textColor)
        }
        .font(.callout)
        .padding(.vertical, 5)
    }
}

// MARK: - ชิ้นส่วนเล็กๆ

private struct ValueRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
        }
        .font(.callout)
    }
}

/// แถบแสดงสัดส่วน 0...1 (marker = เส้นบอกจุด เช่น limit การชาร์จ)
private struct MeterBar: View {
    let fraction: Double
    let color: Color
    var marker: Double?

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(color).frame(width: width * min(max(fraction, 0), 1))
                if let marker {
                    RoundedRectangle(cornerRadius: 1).fill(.primary)
                        .frame(width: 2, height: 12)
                        .offset(x: width * marker - 1)
                }
            }
        }
        .frame(height: 6)
    }
}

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

/// ข้อความก่อน ไอคอนหลัง (เช่น "เซ็นเซอร์ทั้งหมด ›")
private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.title
            configuration.icon.imageScale(.small)
        }
    }
}
