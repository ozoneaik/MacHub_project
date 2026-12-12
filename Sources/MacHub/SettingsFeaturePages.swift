import SwiftUI

// MARK: - แถวคีย์ลัดในหน้าฟีเจอร์ (ใช้ร่วมกันทุกหน้า)

/// แถว "คีย์ลัด ........ ⇧⌘V  เปลี่ยน… ›" — กดแล้วไปหน้าคีย์ลัด (ตั้งคีย์ทุกฟีเจอร์ที่เดียว ตรวจคีย์ซ้ำได้ครบ)
struct HotKeyLinkRow: View {
    let action: HotKeyAction
    let navigate: SettingsNavigate
    /// คีย์เปลี่ยน → แถวนี้อัปเดตตาม
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        Button { navigate(.hotkeys) } label: {
            HStack(spacing: 6) {
                Text(L("คีย์ลัด", "Shortcut"))
                Spacer()
                Text(action.displayText).classicValue()
                Text(L("เปลี่ยน…", "Change…"))
                    .font(Classic.font(12))
                    .foregroundStyle(Classic.chevron)
                ClassicChevron()
            }
        }
        .buttonStyle(ClassicRowButtonStyle())
    }
}

// MARK: - หน้า "คีย์ลัด"

struct HotKeysSettingsView: View {
    @ObservedObject var keyboard: KeyboardInterceptor
    let navigate: SettingsNavigate
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .hotkeys,
                     subtitle: L("ตั้งคีย์ลัดของทุกฟีเจอร์ไว้ที่เดียว ซ้ำกับระบบหรือแอปอื่นจะถามก่อนเสมอ",
                                 "Set every feature's shortcut in one place — you're always asked before a conflicting one is used")) {
            HotKeySettingsSection(keyboard: keyboard)
            HStack(spacing: 10) {
                Button(L("คืนค่าเริ่มต้นทั้งหมด", "Reset all to default")) { settings.resetAllHotKeys() }
                    .disabled(settings.customHotKeys.isEmpty)
                Button(L("ดูคีย์ลัดของ Mac ทั้งหมด", "See all Mac shortcuts")) { navigate(.macShortcuts) }
            }
        }
    }
}

// MARK: - หน้า "ล้างเครื่อง"

/// ค่าตั้งของการสแกน — ตัวสแกนและรายการผลยังอยู่ในหน้าต่างของตัวเอง (ต้องใช้พื้นที่กว้าง)
struct CleanerSettingsView: View {
    let open: @MainActor () -> Void
    let navigate: SettingsNavigate
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        SettingsPage(section: .cleaner,
                     subtitle: L("ค่าตั้งของการสแกน — ตัวสแกนและรายการผลเปิดในหน้าต่างของตัวเอง",
                                 "Scan settings — the scanner and results open in their own window")) {
            CleanerSummaryCard(open: open)
            ClassicSection { HotKeyLinkRow(action: .cleaner, navigate: navigate) }
            criteriaSection
            categoriesSection
        }
    }

    private var criteriaSection: some View {
        ClassicSection(header: L("เกณฑ์", "Criteria"), footer: L("ใช้ตั้งแต่การสแกนครั้งถัดไป", "Applies from the next scan")) {
            ClassicPickerRow(title: L("Downloads เก่า: ไม่ได้เปิดเกิน", "Old downloads: not opened in"),
                             selection: $settings.cleanerCriteria.oldDownloadDays) {
                ForEach(CleanerCriteria.oldDownloadChoices, id: \.self) { Text(CleanerCriteria.daysText($0)).tag($0) }
            }
            ClassicDivider()
            ClassicPickerRow(title: L("ไฟล์ใหญ่: ใหญ่กว่า", "Large files: bigger than"),
                             selection: $settings.cleanerCriteria.largeFileMB) {
                ForEach(CleanerCriteria.largeFileMBChoices, id: \.self) { Text(CleanerCriteria.sizeText($0)).tag($0) }
            }
            ClassicDivider()
            ClassicPickerRow(title: L("ไฟล์ใหญ่: ไม่ได้เปิดเกิน", "Large files: not opened in"),
                             selection: $settings.cleanerCriteria.largeFileDays) {
                ForEach(CleanerCriteria.largeFileDayChoices, id: \.self) { Text(CleanerCriteria.daysText($0)).tag($0) }
            }
            ClassicDivider()
            ClassicPickerRow(title: L("โปรเจคที่ build ภายใน = กำลังใช้", "Projects built within = in use"),
                             selection: $settings.cleanerCriteria.inUseDays) {
                ForEach(CleanerCriteria.inUseChoices, id: \.self) { Text(CleanerCriteria.daysText($0)).tag($0) }
            }
        }
    }

    private var categoriesSection: some View {
        ClassicSection(header: L("หมวดที่สแกน", "Categories to scan"),
                       footer: L("ปรับในหน้าเริ่มสแกนได้เหมือนกัน (ใช้ค่าเดียวกัน)", "Also adjustable on the scan screen (same setting)")) {
            ForEach(Array(CleanCategory.allCases.enumerated()), id: \.element) { index, category in
                if index > 0 { ClassicDivider() }
                Toggle(category.title, isOn: settings.binding(for: category)).classicRow()
            }
        }
    }
}

/// การ์ดบนสุด: ผลสแกนล่าสุด + พื้นที่ดิสก์ + ปุ่มเปิดล้างเครื่อง
private struct CleanerSummaryCard: View {
    let open: @MainActor () -> Void
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        let disk = DiskSpace.current()
        ClassicSection {
            HStack(spacing: 12) {
                ClassicIcon(symbol: SettingsSection.cleaner.icon, color: SettingsSection.cleaner.color, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(lastScanText).font(Classic.font(15, bold: true))
                    Text(L("ดิสก์ว่าง \(disk.available.byteText) จาก \(disk.total.byteText)",
                           "\(disk.available.byteText) free of \(disk.total.byteText)"))
                        .font(Classic.font(12))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button(L("เปิดล้างเครื่อง…", "Open Clean My Mac…")) { open() }
            }
            .padding(12)
        }
    }

    private var lastScanText: String {
        guard let date = settings.lastCleanerScan else { return L("ยังไม่เคยสแกน", "Never scanned") }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = AppLanguage.locale
        let when = formatter.localizedString(for: date, relativeTo: .now)
        let found = settings.lastCleanerFoundBytes.byteText
        return L("สแกนล่าสุด \(when) · เจอ \(found)", "Last scan \(when) · found \(found)")
    }
}

// MARK: - หน้า "คีย์ลัดของ Mac"

/// ใช้หน้าค้นหาคีย์ลัดตัวเดียวกับหน้าต่างคีย์ลัด (ไม่ใส่ใน SettingsPage เพราะมี ScrollView ของตัวเองอยู่แล้ว)
struct MacShortcutsSettingsView: View {
    var body: some View {
        VStack(spacing: 0) {
            ClassicNavBar(title: SettingsSection.macShortcuts.title)
            ShortcutsView()
                .background(Color.white)
        }
    }
}
