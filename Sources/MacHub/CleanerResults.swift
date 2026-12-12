import AppKit
import SwiftUI

// MARK: - หน้าผลการสแกน (หมวดทางซ้าย รายการไฟล์ทางขวา แถบสรุปด้านล่าง)

struct CleanerResultsView: View {
    @ObservedObject var model: CleanerModel

    var body: some View {
        VStack(spacing: 0) {
            ClassicNavBar(title: L("ผลการสแกน", "Scan results")) {
                Button(L("สแกนใหม่", "Rescan")) { model.startOver() }
                    .buttonStyle(ClassicBarButtonStyle(isBack: true))
            } trailing: {
                Button(L("เลือกที่แนะนำ", "Select suggested")) { model.selectSuggested() }
                    .buttonStyle(ClassicBarButtonStyle())
            }
            if model.foundCategories.isEmpty {
                emptyState
            } else {
                HStack(spacing: 0) {
                    ResultsSidebar(model: model).frame(width: 260)
                    Classic.navBorder.frame(width: 1)
                    ResultsDetail(model: model, category: model.focused)
                }
                ResultsToolbar(model: model)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles").font(.system(size: 44))
            Text(L("เครื่องสะอาดแล้ว ไม่เจออะไรให้ลบ", "All clean — nothing to remove")).font(Classic.font(17, bold: true))
        }
        .foregroundStyle(Classic.headerText)
        .embossed()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// หมวดทางซ้าย แบ่งเป็น "ปลอดภัย" กับ "ควรตรวจก่อน"
private struct ResultsSidebar: View {
    @ObservedObject var model: CleanerModel

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                group(L("ปลอดภัย ลบได้เลย", "Safe to remove"), safe: true)
                group(L("ควรตรวจก่อน", "Review first"), safe: false,
                      footer: L("หมวดนี้ไม่ติ๊กให้อัตโนมัติ เพราะอาจเป็นไฟล์ที่คุณยังต้องใช้",
                                "Not selected automatically — you may still need these files"))
            }
            .padding(10)
        }
    }

    @ViewBuilder
    private func group(_ header: String, safe: Bool, footer: String? = nil) -> some View {
        let categories = model.foundCategories.filter { $0.isSafe == safe }
        if !categories.isEmpty {
            ClassicSection(header: header, footer: footer) {
                ForEach(Array(categories.enumerated()), id: \.element) { index, category in
                    if index > 0 { ClassicDivider() }
                    SidebarRow(model: model, category: category)
                }
            }
        }
    }
}

/// แถวหมวด: ช่องติ๊กทั้งหมวด + ชื่อ + ขนาดรวม (กดที่แถว = ดูรายการ)
private struct SidebarRow: View {
    @ObservedObject var model: CleanerModel
    let category: CleanCategory

    var body: some View {
        let isFocused = model.focused == category
        Button { model.focused = category } label: {
            HStack(spacing: 8) {
                ClassicCheckbox(state: model.checkState(of: category)) { model.toggle(category) }
                Text(category.title)
                    .font(Classic.font(13, bold: true))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(model.items(in: category).totalBytes.byteText)
                    .font(Classic.font(12))
                    .foregroundStyle(isFocused ? Color.white : Classic.detailText)
            }
        }
        .buttonStyle(ClassicRowButtonStyle(isSelected: isFocused))
    }
}

/// รายการไฟล์ในหมวดที่เลือก (ใหญ่สุดอยู่บน)
private struct ResultsDetail: View {
    @ObservedObject var model: CleanerModel
    let category: CleanCategory

    var body: some View {
        let items = model.items(in: category)
        VStack(spacing: 0) {
            header(count: items.count)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        ItemRow(item: item, isSelected: model.selected.contains(item.url)) { model.toggle(item) }
                        ClassicDivider()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white)
    }

    private func header(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(category.title).font(Classic.font(17, bold: true))
                Text(L("\(count) รายการ · เลือก \(model.selectedItems(in: category).count)",
                       "\(count) items · \(model.selectedItems(in: category).count) selected"))
                    .font(Classic.font(12))
                    .foregroundStyle(.secondary)
            }
            Text(category.explanation)
                .font(Classic.font(12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Classic.vertical(0xFAFAFA, 0xF0F0F0))
        .overlay(alignment: .bottom) { Classic.rowDivider.frame(height: 1) }
    }
}

/// แถวไฟล์: ช่องติ๊ก · ชื่อ + path · ใช้ล่าสุด · ขนาด · ปุ่มแสดงใน Finder
private struct ItemRow: View {
    let item: CleanItem
    let isSelected: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ClassicCheckbox(state: isSelected ? .on : .off, action: toggle)
            nameAndPath
                .frame(maxWidth: .infinity, alignment: .leading)  // ชื่อยาว → ตัดเป็น … ไม่ดันคอลัมน์อื่นออกนอกจอ
                .layoutPriority(-1)
            Text(item.lastUsed?.lastUsedText ?? "")
                .font(Classic.font(11.5))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
                .frame(width: 120, alignment: .trailing)
            Text(item.bytes.byteText)
                .font(Classic.font(13, bold: true))
                .frame(width: 72, alignment: .trailing)
            Button { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } label: {
                Image(systemName: "magnifyingglass").foregroundStyle(Classic.chevron)
            }
            .buttonStyle(.plain)
            .help(L("แสดงใน Finder", "Show in Finder"))
            .accessibilityLabel(L("แสดงใน Finder", "Show in Finder"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(item.isInUse ? Color(hex: 0xFFFBF0) : Color.white)
    }

    private var nameAndPath: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(item.name).font(Classic.font(13.5, bold: true)).lineLimit(1)
                if item.isInUse { InUseBadge() }
            }
            Text(item.url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

/// ป้ายส้ม "กำลังใช้" (โปรเจคที่เพิ่ง build → ไม่ติ๊กให้)
private struct InUseBadge: View {
    var body: some View {
        Text(L("กำลังใช้", "In use"))
            .font(Classic.font(10, bold: true))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Classic.vertical(0xFDB45C, 0xD9690A), in: Capsule())
    }
}

/// แถบล่าง: ขนาดที่เลือก + ปุ่มแดงลบ
private struct ResultsToolbar: View {
    @ObservedObject var model: CleanerModel

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(L("เลือกแล้ว", "Selected") + " \(model.selectedItems.totalBytes.byteText)")
                    .font(Classic.font(16, bold: true))
                Text(L("จากที่เจอทั้งหมด \(model.allItems.totalBytes.byteText) · \(model.foundCategories.count) หมวด",
                       "of \(model.allItems.totalBytes.byteText) found · \(model.foundCategories.count) categories"))
                    .font(Classic.font(11.5))
            }
            .foregroundStyle(.white)
            .engraved()
            Spacer()
            if model.isCleaning { ProgressView().controlSize(.small) }
            Button(role: .destructive) { model.isConfirming = true } label: {
                Label(L("ย้ายไปถังขยะ…", "Move to Trash…"), systemImage: "trash")
            }
            .disabled(model.selected.isEmpty || model.isCleaning)
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .background(Classic.navGradient)
        .overlay(alignment: .top) { Classic.navBorder.frame(height: 1) }
    }
}

// MARK: - กล่องยืนยันก่อนลบ (แบบ UIAlertView ของ iOS 6)

struct CleanerConfirmView: View {
    @ObservedObject var model: CleanerModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .onTapGesture { model.isConfirming = false }
            VStack(spacing: 12) {
                Text(L("ลบ \(model.selectedItems.totalBytes.byteText) ใช่ไหม?", "Remove \(model.selectedItems.totalBytes.byteText)?"))
                    .font(Classic.font(17, bold: true))
                Text(L("ไฟล์จะถูกย้ายไปถังขยะ กู้คืนได้จนกว่าจะล้างถัง", "Files go to the Trash and can be restored until you empty it."))
                    .font(Classic.font(13))
                    .multilineTextAlignment(.center)
                summary
                buttons
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(width: 330)
            .background(alertBackground)
        }
    }

    /// ลบอะไรบ้าง แยกตามหมวด
    private var summary: some View {
        VStack(spacing: 4) {
            ForEach(model.foundCategories) { category in
                let chosen = model.selectedItems(in: category)
                if !chosen.isEmpty {
                    SummaryLine(category: category, count: chosen.count, bytes: chosen.totalBytes)
                }
            }
        }
        .padding(10)
        .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
    }

    /// ปุ่มหลัก = ย้ายไปถังขยะ (กู้คืนได้) / ลบถาวรเป็นทางเลือกรอง / esc = ยกเลิก
    private var buttons: some View {
        VStack(spacing: 8) {
            AlertButton(title: L("ย้ายไปถังขยะ", "Move to Trash"), gradient: Classic.barButtonGradient) {
                model.clean(permanently: false)
            }
            AlertButton(title: L("ลบถาวรทันที", "Delete permanently"), gradient: Classic.destructiveGradient) {
                model.clean(permanently: true)
            }
            AlertButton(title: L("ยกเลิก", "Cancel"), gradient: Classic.glossy(0x5A6C8C, 0x33456A, 0x2A3B5F, 0x223252)) {
                model.isConfirming = false
            }
            .keyboardShortcut(.cancelAction)
        }
    }

    private var alertBackground: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return shape.fill(Classic.vertical(0x46629A, 0x14285A))
            .overlay(Classic.gloss.clipShape(shape).opacity(0.5))
            .overlay(shape.strokeBorder(Color.white.opacity(0.85), lineWidth: 2))
            .shadow(color: .black.opacity(0.6), radius: 12, x: 0, y: 6)
    }
}

/// หนึ่งบรรทัดสรุป (ถังขยะเป็นสีส้ม เพราะล้างแล้วกู้คืนไม่ได้)
private struct SummaryLine: View {
    let category: CleanCategory
    let count: Int
    let bytes: Int64

    var body: some View {
        let isTrash = category == .trash
        HStack {
            Text(isTrash ? L("ถังขยะ — ล้างถาวร กู้คืนไม่ได้", "Trash — emptied, can't be undone") : "\(category.title) (\(count))")
            Spacer()
            Text(bytes.byteText).bold()
        }
        .font(Classic.font(12.5))
        .foregroundStyle(isTrash ? Color(hex: 0xFFD48A) : Color.white)
    }
}

/// ปุ่มในกล่องยืนยัน (เต็มความกว้าง ไล่สีมันวาว)
private struct AlertButton: View {
    let title: String
    let gradient: LinearGradient
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7)
        Button(action: action) {
            Text(title)
                .font(Classic.font(15, bold: true))
                .engraved()
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(gradient, in: shape)
                .overlay(shape.strokeBorder(Color.black.opacity(0.55)))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - หน้าเสร็จแล้ว

struct CleanerDoneView: View {
    @ObservedObject var model: CleanerModel

    var body: some View {
        let outcome = model.outcome
        VStack(spacing: 0) {
            ClassicNavBar(title: L("เสร็จแล้ว", "Done"))
            VStack(spacing: 16) {
                DoneBadge()
                Text(headline(outcome))
                    .font(Classic.font(24, bold: true))
                    .foregroundStyle(Classic.navBorder)
                    .embossed()
                ClassicSection(footer: footer(outcome)) {
                    ClassicValueRow(title: L("ย้ายไปถังขยะ", "Moved to Trash"), value: outcome.trashedBytes.byteText)
                    ClassicDivider()
                    ClassicValueRow(title: L("ลบถาวร", "Deleted permanently"), value: outcome.deletedBytes.byteText)
                    ClassicDivider()
                    ClassicValueRow(title: L("ดิสก์ว่างตอนนี้", "Free space now"), value: model.disk.available.byteText)
                }
                Spacer(minLength: 0)
                actions
            }
            .padding(.horizontal, 150)
            .padding(.vertical, 22)
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button(L("เปิดถังขยะ", "Open Trash")) { NSWorkspace.shared.open(FileRemover.trashURL) }
                .buttonStyle(ClassicLargeButtonStyle(prominent: false))
            Button(L("เสร็จ", "Done")) {
                model.startOver()
                NSApp.keyWindow?.performClose(nil)
            }
            .buttonStyle(ClassicLargeButtonStyle())
        }
    }

    /// ลบถาวร = ได้พื้นที่คืนจริง / ย้ายไปถังขยะ = ยังไม่ได้คืนจนกว่าจะล้างถัง
    private func headline(_ outcome: CleanOutcome) -> String {
        outcome.deletedBytes > 0
            ? L("คืนพื้นที่ได้", "Freed") + " \(outcome.deletedBytes.byteText)"
            : L("ย้ายไปถังขยะ", "Moved to Trash") + " \(outcome.trashedBytes.byteText)"
    }

    private func footer(_ outcome: CleanOutcome) -> String? {
        var lines: [String] = []
        if outcome.trashedBytes > 0 {
            lines.append(L("ไฟล์ในถังขยะยังกินพื้นที่อยู่ ล้างถังเมื่อแน่ใจแล้วจึงจะได้พื้นที่คืน",
                           "Files in the Trash still use space — empty it when you're sure to get the space back."))
        }
        if outcome.failedCount > 0 {
            lines.append(L("ลบไม่สำเร็จ \(outcome.failedCount) รายการ (อาจถูกแอปอื่นใช้อยู่ หรือไม่มีสิทธิ์)",
                           "\(outcome.failedCount) items couldn't be removed (in use by another app, or no permission)."))
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}

/// วงกลมเขียวมันวาว + เครื่องหมายถูก
private struct DoneBadge: View {
    var body: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 40, weight: .bold))
            .foregroundStyle(.white)
            .engraved()
            .frame(width: 84, height: 84)
            .background(Classic.vertical(0x6EDB6E, 0x2E9E2E), in: Circle())
            .overlay(Classic.gloss.clipShape(Circle()))
            .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
    }
}
