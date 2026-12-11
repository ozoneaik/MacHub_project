import SwiftUI

/// ตั้งรอบการอ่านค่าของแต่ละเซ็นเซอร์ (อยู่ในหน้า "อุณหภูมิ & RAM")
/// RAM หนึ่งกล่อง + เซ็นเซอร์อุณหภูมิกลุ่มละกล่อง: แถวบนตั้งทั้งกลุ่ม กดขยายเพื่อตั้งรายตัว
struct SensorIntervalSettings: View {
    let sensors: [SensorDescriptor]
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        ClassicSection(header: L("รอบการอ่านค่า", "Read interval"), footer: Self.footer) {
            IntervalPickerRow(title: "RAM", keys: [SensorIntervals.ramKey])
        }
        ForEach(groups, id: \.category) { group in
            SensorGroupSection(category: group.category, sensors: group.sensors)
        }
        if !settings.sensorIntervals.custom.isEmpty {
            Button(L("คืนค่าเริ่มต้นทั้งหมด", "Reset all to default")) { settings.sensorIntervals.custom = [:] }
        }
    }

    /// จัดกลุ่มตาม SensorCategory (เรียงตามลำดับใน enum, ข้ามกลุ่มที่เครื่องนี้ไม่มี)
    private var groups: [(category: SensorCategory, sensors: [SensorDescriptor])] {
        SensorCategory.allCases.compactMap { category in
            let inGroup = sensors.filter { $0.category == category }
            return inGroup.isEmpty ? nil : (category, inGroup)
        }
    }

    private static var footer: String {
        let defaultLabel = SensorIntervals.label(SensorIntervals.defaultSeconds)
        return L("ค่าเริ่มต้น \(defaultLabel) · อ่านถี่ = ตัวเลขสดกว่า แต่ปลุกเครื่องบ่อยขึ้น ใช้แบตเพิ่มเล็กน้อย\n"
                 + "ตัวที่ยังไม่ถึงรอบจะแสดงค่าล่าสุดที่อ่านได้",
                 "Default: \(defaultLabel) · Faster = fresher numbers, but wakes the Mac more and uses a bit more battery\n"
                 + "Sensors not yet due show their last reading")
    }
}

/// กล่องของเซ็นเซอร์ 1 กลุ่ม เช่น "CPU performance core"
private struct SensorGroupSection: View {
    let category: SensorCategory
    let sensors: [SensorDescriptor]
    @State private var isExpanded = false

    var body: some View {
        ClassicSection(header: category.name) {
            IntervalPickerRow(title: sensors.count == 1 ? sensors[0].name : L("ทั้งกลุ่ม (\(sensors.count) ตัว)", "Whole group (\(sensors.count))"),
                              keys: sensors.map(\.key))
            if sensors.count > 1 {
                ClassicDivider()
                expandButton
                if isExpanded {
                    ForEach(sensors) { sensor in
                        ClassicDivider()
                        IntervalPickerRow(title: sensor.name, keys: [sensor.key])
                    }
                }
            }
        }
    }

    private var expandButton: some View {
        Button { withAnimation(.easeOut(duration: 0.15)) { isExpanded.toggle() } } label: {
            HStack {
                Text(isExpanded ? L("ซ่อนรายตัว", "Hide individual") : L("ตั้งรายตัว", "Set individually"))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Classic.chevron)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
            }
        }
        .buttonStyle(ClassicRowButtonStyle())
    }
}

/// แถว "ชื่อ ........ [ทุก X วินาที ▾]" — keys หลายตัว = ตั้งพร้อมกันทั้งชุด
private struct IntervalPickerRow: View {
    let title: String
    let keys: [String]
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        ClassicPickerRow(title: title, selection: selection) {
            // ค่าไม่เท่ากันทั้งชุด → มีตัวเลือก "หลายค่า" ให้แสดง (เลือกไม่ได้)
            if settings.sensorIntervals.commonSeconds(for: keys) == nil {
                Text(L("หลายค่า", "Mixed")).tag(Int?.none)
            }
            ForEach(SensorIntervals.choices, id: \.self) { seconds in
                Text(SensorIntervals.label(seconds)).tag(Int?.some(seconds))
            }
        }
    }

    /// อ่าน: ค่าร่วมของทั้งชุด / เขียน: ตั้งค่าให้ทุก key ในชุด
    private var selection: Binding<Int?> {
        Binding(
            get: { settings.sensorIntervals.commonSeconds(for: keys) },
            set: { newValue in
                guard let newValue else { return }
                settings.sensorIntervals.set(newValue, for: keys)
            }
        )
    }
}
