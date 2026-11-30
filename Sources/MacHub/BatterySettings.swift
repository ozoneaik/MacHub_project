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
        SettingsPage(section: .battery, subtitle: "จำกัดการชาร์จ, discharge, กันร้อน และ sleep") {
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
        Section {
            Text(manager.statusLine)
                .font(.system(size: 13, weight: .medium))
            if let error = manager.errorMessage {
                Text("⚠️ \(error)")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            Toggle("แสดงสถานะแบตใน dashboard", isOn: $settings.showBatteryInDashboard)
        } header: {
            Text("สถานะ")
        }
    }

    private var limitSection: some View {
        Section {
            Toggle("จำกัดการชาร์จ", isOn: Binding(
                get: { manager.config.isLimitOn },
                set: { on in manager.update { $0.limit = on ? Int(draftLimit) : 0 } }
            ))
            if manager.config.isLimitOn {
                HStack {
                    Slider(value: $draftLimit, in: Self.doubleRange(ChargeConfig.limitRange), step: 5) { editing in
                        if !editing { manager.update { $0.limit = Int(draftLimit) } }
                    }
                    Text("\(Int(draftLimit))%")
                        .font(.system(size: 13).monospacedDigit())
                        .frame(width: 40, alignment: .trailing)
                }
                caption("ถึงค่าที่ตั้ง → หยุดชาร์จ (เครื่องใช้ไฟจากสายแทน) · แบตลดลง \(ChargeConfig.resumeGap)% → ชาร์จต่อ")
            }
        } header: {
            Text("จำกัดการชาร์จ")
        }
    }

    private var dischargeSection: some View {
        Section {
            Toggle("Discharge อัตโนมัติเมื่อแบตเกินค่าที่จำกัด", isOn: manager.binding(\.autoDischarge))
                .disabled(!manager.config.isLimitOn)

            HStack {
                if let target = manager.config.dischargeTarget {
                    Text("กำลัง discharge ลงไปที่ \(target)%")
                    Spacer()
                    Button("หยุด") { manager.update { $0.dischargeTarget = nil } }
                } else {
                    Stepper("Discharge ครั้งเดียวลงไปที่ \(dischargeTarget)%",
                            value: $dischargeTarget, in: ChargeConfig.dischargeRange, step: 5)
                    Spacer()
                    Button("เริ่ม") { manager.update { $0.dischargeTarget = dischargeTarget } }
                }
            }
            caption("Discharge = ตัดไฟจากสายชาร์จ ให้เครื่องใช้แบตจนลดลงถึงค่าที่ตั้ง ทั้งที่เสียบสายอยู่")
        } header: {
            Text("Discharge")
        }
    }

    private var heatSection: some View {
        Section {
            Picker("หยุดชาร์จเมื่อแบตร้อนถึง", selection: manager.binding(\.heatLimit)) {
                ForEach(heatChoices, id: \.self) { value in
                    Text(value == 0 ? "ปิด" : Double(value).celsiusText(decimals: 0)).tag(value)
                }
            }
            .pickerStyle(.segmented)
            caption("เย็นลง \(ChargeConfig.heatGap.celsiusText(decimals: 0)) แล้วชาร์จต่อ")
        } header: {
            Text("กันร้อน")
        }
    }

    private var sleepSection: some View {
        Section {
            Toggle("ไม่ให้ sleep จนกว่าจะชาร์จถึงค่าที่จำกัด", isOn: manager.binding(\.preventSleep))
            caption("ใช้เฉพาะตอนเสียบสาย กันได้แม้พับจอ ถ้าเครื่อง sleep ไปก่อน (เช่นแบตไม่ได้เสียบสาย) จะหยุดชาร์จไว้ระหว่าง sleep แทน")
        } header: {
            Text("Sleep")
        }
    }

    private var helperSection: some View {
        Section {
            HStack {
                switch manager.installState {
                case .installed:
                    Text("✓ ติดตั้งแล้ว · ทำงานแม้ปิด MacHub")
                    Spacer()
                    Button("ถอนการติดตั้ง…", role: .destructive) { confirmUninstall() }
                case .needsUpdate:
                    Text("ตัวช่วยต้องอัปเดต")
                    Spacer()
                    Button("อัปเดต (ใส่รหัส admin)") { manager.install() }
                case .notInstalled:
                    Text("ต้องติดตั้งตัวช่วยก่อนใช้งาน")
                    Spacer()
                    Button("ติดตั้ง (ใส่รหัส admin)") { manager.install() }
                }
            }
        } header: {
            Text("ตัวช่วย")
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
        alert.messageText = "ถอนการติดตั้งตัวช่วยจัดการแบต?"
        alert.informativeText = "การชาร์จจะกลับเป็นปกติ (ชาร์จเต็ม 100%) และค่าตั้งทั้งหมดจะถูกลบ"
        alert.addButton(withTitle: "ถอนการติดตั้ง")
        alert.addButton(withTitle: "ยกเลิก")
        if alert.runModal() == .alertFirstButtonReturn { manager.uninstall() }
    }
}
