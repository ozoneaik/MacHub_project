import AppKit
import SwiftUI
import SMCKit

/// หน้า "แบตเตอรี่" ในหน้าตั้งค่า
struct BatterySettingsView: View {
    @ObservedObject var manager: BatteryManager
    @ObservedObject private var settings = AppSettings.shared

    // ค่าที่กำลังลาก slider อยู่ (บันทึกจริงตอนปล่อยเมาส์ จะได้ไม่เรียก sudo ถี่ๆ)
    @State private var draftLimit: Double = 80
    @State private var dischargeTarget = 50

    private let heatChoices = [0, 35, 40, 45]

    var body: some View {
        SettingsPage(section: .battery, subtitle: L("จำกัดการชาร์จ, discharge, กันร้อน และ sleep", "Charge limit, discharge, heat protection and sleep")) {
            statusSection
            // ยังไม่ติดตั้งตัวช่วย → ตั้งค่าไม่ได้
            Group {
                limitSection
                dischargeSection
                heatSection
                sleepSection
            }
            .disabled(!manager.isInstalled)
            helperSection
        }
        .onAppear {
            manager.checkInstallState()
            manager.refresh()
            syncDraft()
        }
        .onChange(of: manager.config.limit) { syncDraft() }
    }

    private var statusSection: some View {
        ClassicSection(header: L("สถานะ", "Status")) {
            VStack(alignment: .leading, spacing: 4) {
                Text(manager.statusLine)
                    .font(Classic.font(13, bold: true))
                if let error = manager.errorMessage {
                    Text("⚠️ \(error)")
                        .font(Classic.font(11))
                        .foregroundStyle(.red)
                }
            }
            .classicRow()
            ClassicDivider()
            Toggle(L("แสดงสถานะแบตใน dashboard", "Show battery status in dashboard"), isOn: $settings.showBatteryInDashboard).classicRow()
        }
    }

    private var limitSection: some View {
        ClassicSection(header: L("จำกัดการชาร์จ", "Charge limit"), footer: manager.config.isLimitOn
                       ? L("ถึงค่าที่ตั้ง → หยุดชาร์จ (เครื่องใช้ไฟจากสายแทน) · แบตลดลง \(ChargeConfig.resumeGap)% → ชาร์จต่อ",
                           "At the limit → stop charging (runs on adapter power) · drops \(ChargeConfig.resumeGap)% → charge again")
                       : nil) {
            Toggle(L("จำกัดการชาร์จ", "Limit charging"), isOn: Binding(
                get: { manager.config.isLimitOn },
                set: { on in manager.update { $0.limit = on ? Int(draftLimit) : 0 } }
            ))
            .classicRow()
            if manager.config.isLimitOn {
                ClassicDivider()
                HStack(spacing: 10) {
                    ClassicSlider(value: $draftLimit, range: Self.doubleRange(ChargeConfig.limitRange), step: 5) { editing in
                        if !editing { manager.update { $0.limit = Int(draftLimit) } }
                    }
                    Text("\(Int(draftLimit))%")
                        .classicValue()
                        .frame(width: 44, alignment: .trailing)
                }
                .classicRow(minHeight: 44)
            }
        }
    }

    private var dischargeSection: some View {
        ClassicSection(header: "Discharge",
                       footer: L("Discharge = ตัดไฟจากสายชาร์จ ให้เครื่องใช้แบตจนลดลงถึงค่าที่ตั้ง ทั้งที่เสียบสายอยู่",
                                 "Discharge = cut adapter power so the Mac runs on battery down to the target, even while plugged in")) {
            Toggle(L("Discharge อัตโนมัติเมื่อแบตเกินค่าที่จำกัด", "Auto-discharge when above the limit"), isOn: manager.binding(\.autoDischarge))
                .disabled(!manager.config.isLimitOn)
                .classicRow()
            ClassicDivider()
            HStack {
                if let target = manager.config.dischargeTarget {
                    Text(L("กำลัง discharge ลงไปที่ \(target)%", "Discharging to \(target)%"))
                    Spacer()
                    Button(L("หยุด", "Stop")) { manager.update { $0.dischargeTarget = nil } }
                } else {
                    Stepper(L("Discharge ครั้งเดียวลงไปที่ \(dischargeTarget)%", "Discharge once to \(dischargeTarget)%"),
                            value: $dischargeTarget, in: ChargeConfig.dischargeRange, step: 5)
                    Spacer()
                    Button(L("เริ่ม", "Start")) { manager.update { $0.dischargeTarget = dischargeTarget } }
                }
            }
            .classicRow()
        }
    }

    private var heatSection: some View {
        ClassicSection(header: L("กันร้อน", "Heat protection"),
                       footer: L("เย็นลง \(ChargeConfig.heatGap.celsiusText(decimals: 0)) แล้วชาร์จต่อ",
                                 "Charging resumes after cooling by \(ChargeConfig.heatGap.celsiusText(decimals: 0))")) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L("หยุดชาร์จเมื่อแบตร้อนถึง", "Pause charging at"))
                Picker(L("หยุดชาร์จเมื่อแบตร้อนถึง", "Pause charging at"), selection: manager.binding(\.heatLimit)) {
                    ForEach(heatChoices, id: \.self) { value in
                        Text(value == 0 ? L("ปิด", "Off") : Double(value).celsiusText(decimals: 0)).tag(value)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .classicRow()
        }
    }

    private var sleepSection: some View {
        ClassicSection(header: "Sleep",
                       footer: L("ใช้เฉพาะตอนเสียบสาย กันได้แม้พับจอ ถ้าเครื่อง sleep ไปก่อน (เช่นแบตไม่ได้เสียบสาย) จะหยุดชาร์จไว้ระหว่าง sleep แทน",
                                 "Only while plugged in, even with the lid closed. If the Mac sleeps anyway (e.g. unplugged), charging pauses during sleep instead")) {
            Toggle(L("ไม่ให้ sleep จนกว่าจะชาร์จถึงค่าที่จำกัด", "Prevent sleep until charged to the limit"), isOn: manager.binding(\.preventSleep)).classicRow()
        }
    }

    private var helperSection: some View {
        ClassicSection(header: L("ตัวช่วย", "Helper")) {
            HStack {
                switch manager.installState {
                case .installed:
                    Text(L("✓ ติดตั้งแล้ว · ทำงานแม้ปิด MacHub", "✓ Installed · works even when MacHub is closed"))
                    Spacer()
                    Button(L("ถอนการติดตั้ง…", "Uninstall…"), role: .destructive) { confirmUninstall() }
                case .needsUpdate:
                    Text(L("ตัวช่วยต้องอัปเดต", "Helper needs an update"))
                    Spacer()
                    Button(L("อัปเดต (ใส่รหัส admin)", "Update (admin password)")) { manager.install() }
                case .notInstalled:
                    Text(L("ต้องติดตั้งตัวช่วยก่อนใช้งาน", "Install the helper to use this"))
                    Spacer()
                    Button(L("ติดตั้ง (ใส่รหัส admin)", "Install (admin password)")) { manager.install() }
                }
            }
            .classicRow()
        }
    }

    private static func doubleRange(_ range: ClosedRange<Int>) -> ClosedRange<Double> {
        Double(range.lowerBound)...Double(range.upperBound)
    }

    private func syncDraft() {
        if manager.config.isLimitOn { draftLimit = Double(manager.config.limit) }
    }

    private func confirmUninstall() {
        let alert = NSAlert()
        alert.messageText = L("ถอนการติดตั้งตัวช่วยจัดการแบต?", "Uninstall the battery helper?")
        alert.informativeText = L("การชาร์จจะกลับเป็นปกติ (ชาร์จเต็ม 100%) และค่าตั้งทั้งหมดจะถูกลบ", "Charging returns to normal (up to 100%) and all battery settings are removed.")
        alert.addButton(withTitle: L("ถอนการติดตั้ง", "Uninstall"))
        alert.addButton(withTitle: L("ยกเลิก", "Cancel"))
        if alert.runModal() == .alertFirstButtonReturn { manager.uninstall() }
    }
}
