import AppKit
import SwiftUI

/// หน้าต่าง "ล้างเครื่อง" — สแกนหาไฟล์ที่ลบได้ แล้วให้ผู้ใช้เลือกเองว่าจะลบอะไร
/// ปิดหน้าต่างระหว่างสแกน → สแกนต่อเบื้องหลัง เปิดใหม่เห็นความคืบหน้าเดิม
@MainActor
final class CleanerWindowController {
    private let model = CleanerModel()
    private let window: HostingWindow

    init() {
        let model = model
        window = HostingWindow(
            title: "ล้างเครื่อง",
            size: CGSize(width: 780, height: 600),
            style: [.titled, .closable, .miniaturizable, .resizable],
            configure: { window in
                window.minSize = CGSize(width: 720, height: 520)
                window.appearance = NSAppearance(named: .aqua)  // ธีม iOS 6 → แถบหัวหน้าต่างสว่างเสมอ
            },
            content: { CleanerView(model: model) }
        )
    }

    func show() {
        if model.phase == .start { model.refreshDisk() }
        window.show()
    }
}

/// สลับหน้าตามขั้นตอน: เริ่ม → สแกน → ผล → เสร็จ (กล่องยืนยันซ้อนทับหน้าผล)
struct CleanerView: View {
    @ObservedObject var model: CleanerModel

    var body: some View {
        page
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(PinstripeBackground())
            .overlay { if model.isConfirming { CleanerConfirmView(model: model) } }
            .toggleStyle(ClassicSwitchStyle())
            .buttonStyle(ClassicButtonStyle())
            .environment(\.colorScheme, .light)  // ธีม iOS 6 มีแต่โหมดสว่าง
    }

    @ViewBuilder
    private var page: some View {
        switch model.phase {
        case .start: CleanerStartView(model: model)
        case .scanning: CleanerScanningView(model: model)
        case .results: CleanerResultsView(model: model)
        case .done: CleanerDoneView(model: model)
        }
    }
}

// MARK: - หน้าเริ่มสแกน

struct CleanerStartView: View {
    @ObservedObject var model: CleanerModel
    @State private var hasDiskAccess = Permissions.hasFullDiskAccess

    var body: some View {
        VStack(spacing: 0) {
            ClassicNavBar(title: "ล้างเครื่อง")
            HStack(alignment: .top, spacing: 16) {
                sidePanel.frame(width: 290)
                ScrollView { categoryList.padding(.bottom, 8) }
            }
            .padding(16)
        }
        // กลับมาจาก System Settings → เช็กสิทธิ์ใหม่
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            hasDiskAccess = Permissions.hasFullDiskAccess
        }
    }

    private var sidePanel: some View {
        VStack(spacing: 14) {
            DiskSpaceSection(disk: model.disk)
            if !hasDiskAccess { DiskAccessBanner() }
            Spacer(minLength: 0)
            Button { model.startScan() } label: { Label("เริ่มสแกน", systemImage: "magnifyingglass") }
                .buttonStyle(ClassicLargeButtonStyle())
                .disabled(model.enabled.isEmpty)
            ClassicFooter(text: "ยังไม่ลบอะไรจนกว่าคุณจะยืนยัน")
        }
        .frame(maxHeight: .infinity)
    }

    private var categoryList: some View {
        ClassicSection(header: "สิ่งที่จะสแกน") {
            ForEach(Array(CleanCategory.allCases.enumerated()), id: \.element) { index, category in
                if index > 0 { ClassicDivider() }
                Toggle(isOn: model.binding(for: category)) { CategoryLabel(category: category) }
                    .classicRow(minHeight: 50)
            }
        }
    }
}

/// ไอคอน + ชื่อหมวด + คำอธิบายสั้น
private struct CategoryLabel: View {
    let category: CleanCategory

    var body: some View {
        HStack(spacing: 10) {
            ClassicIcon(symbol: category.icon, color: category.color)
            VStack(alignment: .leading, spacing: 1) {
                Text(category.title)
                Text(category.subtitle)
                    .font(Classic.font(11))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// ชื่อไดรฟ์ + พื้นที่ว่าง + แถบที่ใช้ไป
private struct DiskSpaceSection: View {
    let disk: DiskSpace

    var body: some View {
        ClassicSection(header: "พื้นที่ดิสก์") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(disk.name)
                    Spacer()
                    Text("ว่าง \(disk.available.byteText)").classicValue()
                }
                ClassicMeter(fraction: disk.usedFraction, tint: disk.usedFraction > 0.9 ? .red : .orange)
                Text("ใช้ไป \(disk.used.byteText) จาก \(disk.total.byteText)")
                    .font(Classic.font(12))
                    .foregroundStyle(.secondary)
            }
            .classicRow()
            .padding(.vertical, 4)
        }
    }
}

/// กล่องเหลืองเตือนเมื่อยังไม่ได้ Full Disk Access (กดแล้วเปิด System Settings)
private struct DiskAccessBanner: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        Button { Permissions.openFullDiskAccessSettings() } label: {
            VStack(alignment: .leading, spacing: 4) {
                Label("ยังไม่ได้สิทธิ์ Full Disk Access", systemImage: "exclamationmark.triangle.fill")
                    .font(Classic.font(12, bold: true))
                Text("สแกนแคช log และถังขยะได้ไม่ครบ — กดเพื่อเปิด System Settings")
                    .font(Classic.font(11))
            }
            .foregroundStyle(Color(hex: 0x6B4A00))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Classic.vertical(0xFFF6C4, 0xF8E27A), in: shape)
            .overlay(shape.strokeBorder(Color(hex: 0xC9A53A)))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - หน้ากำลังสแกน

struct CleanerScanningView: View {
    @ObservedObject var model: CleanerModel

    var body: some View {
        VStack(spacing: 0) {
            ClassicNavBar(title: "กำลังสแกน…")
            VStack(spacing: 16) {
                foundTotal
                ClassicMeter(fraction: model.scanProgress)
                ClassicSection {
                    ForEach(Array(model.scanOrder.enumerated()), id: \.element) { index, category in
                        if index > 0 { ClassicDivider() }
                        ScanStatusRow(category: category, status: model.statuses[category] ?? .waiting,
                                      bytes: model.items(in: category).totalBytes)
                    }
                }
                Spacer(minLength: 0)
                Button("ยกเลิก") { model.cancelScan() }
                    .buttonStyle(ClassicLargeButtonStyle(prominent: false))
                    .frame(width: 200)
                ClassicFooter(text: "ปิดหน้าต่างนี้ได้ — สแกนต่อเบื้องหลัง")
            }
            .padding(.horizontal, 110)
            .padding(.vertical, 18)
        }
    }

    private var foundTotal: some View {
        VStack(spacing: 2) {
            Text("เจอไฟล์ที่น่าจะลบได้แล้ว")
                .font(Classic.font(13, bold: true))
                .foregroundStyle(Classic.headerText)
            Text(model.allItems.totalBytes.byteText)
                .font(Classic.font(38, bold: true))
                .foregroundStyle(Classic.navBorder)
                .monospacedDigit()
        }
        .embossed()
    }
}

/// หนึ่งแถวสถานะ: ✓ เสร็จ / หมุน = กำลังสแกน / วงเทา = รอคิว
private struct ScanStatusRow: View {
    let category: CleanCategory
    let status: CleanerModel.ScanStatus
    let bytes: Int64

    var body: some View {
        HStack(spacing: 10) {
            indicator.frame(width: 18, height: 18)
            Text(category.title)
            Spacer()
            Text(trailingText).classicValue()
        }
        .classicRow(minHeight: 36)
        .foregroundStyle(status == .waiting ? Color.secondary : Color.primary)
    }

    @ViewBuilder
    private var indicator: some View {
        switch status {
        case .finished: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .scanning: ProgressView().controlSize(.small)
        case .waiting: Circle().strokeBorder(Color.gray.opacity(0.4), lineWidth: 2)
        }
    }

    private var trailingText: String {
        switch status {
        case .finished: bytes.byteText
        case .scanning: "กำลังสแกน…"
        case .waiting: "รอคิว"
        }
    }
}
