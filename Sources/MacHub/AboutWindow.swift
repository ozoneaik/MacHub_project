import AppKit
import SwiftUI

/// หน้าต่าง "About me" (เปิดจากชื่อผู้สร้างท้าย dashboard หรือหน้าตั้งค่า)
@MainActor
final class AboutWindowController {
    private let window = HostingWindow(
        title: "About me",
        size: CGSize(width: 420, height: 600),
        style: [.titled, .closable, .fullSizeContentView],
        configure: { $0.titlebarAppearsTransparent = true },
        content: { AboutView() }
    )

    func show() {
        window.show()
    }
}

struct AboutView: View {
    // ---- แก้ข้อมูลส่วนตัวตรงนี้ ----
    private let name = "ozoneaik"
    private var bio: String {
        L("นักพัฒนาผู้สร้าง MacHub — ชอบทำเครื่องมือเล็กๆ ที่ทำให้ใช้ Mac สะดวกขึ้น",
          "The developer behind MacHub — loves building small tools that make the Mac nicer to use")
    }
    private var links: [(icon: String, title: String, url: String)] {
        [
            ("chevron.left.forwardslash.chevron.right", "GitHub", "https://github.com/ozoneaik"),
            ("envelope.fill", L("อีเมล", "Email"), "mailto:aofphuwadech@gmail.com"),
            ("person.2.fill", "Facebook", "https://facebook.com/"),
        ]
    }
    // --------------------------------

    /// คำนวณใหม่ทุกครั้ง → เปลี่ยนภาษา/คีย์ลัดแล้วเปลี่ยนตาม
    private var features: [(String, String)] {
        [
            ("thermometer.medium", L("ดูอุณหภูมิ CPU / GPU และ RAM", "CPU / GPU temperature and RAM")),
            ("battery.75percent", L("จำกัดการชาร์จแบต", "Battery charge limit")),
            ("doc.on.clipboard", L("ประวัติ Clipboard", "Clipboard history") + " (\(HotKeyAction.clipboard.displayText))"),
            ("eyedropper", L("เลือกสีจากหน้าจอ", "Screen color picker") + " (\(HotKeyAction.colorPicker.displayText))"),
            ("keyboard", L("ล็อกคีย์บอร์ดเพื่อทำความสะอาด", "Keyboard lock for cleaning")),
            ("sparkles", L("ล้างเครื่อง", "Clean my Mac")),
            ("command", L("สรุปคีย์ลัดของ Mac", "Mac shortcuts cheat sheet") + " (\(HotKeyAction.shortcuts.displayText))"),
        ]
    }

    private let gradient = LinearGradient.brand

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        VStack(spacing: 20) {
            profileImage
                .padding(.top, 36)

            VStack(spacing: 8) {
                Text(name)
                    .font(.system(size: 40, weight: .heavy))
                    .foregroundStyle(gradient)
                Text(bio)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            HStack(spacing: 10) {
                ForEach(links, id: \.title) { link in
                    if let url = URL(string: link.url) {
                        Link(destination: url) {
                            Label(link.title, systemImage: link.icon)
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(.quaternary, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider().padding(.horizontal, 32)

            VStack(alignment: .leading, spacing: 10) {
                Text("MacHub  v\(version)")
                    .font(.system(size: 15, weight: .bold))
                ForEach(features, id: \.1) { icon, text in
                    Label(text, systemImage: icon)
                        .font(.system(size: 13))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .cardBackground()
            .padding(.horizontal, 32)

            Spacer(minLength: 0)
        }
        .frame(width: 420, height: 600)
    }

    /// ใช้ Resources/Profile.png ถ้ามี ไม่งั้นใช้ไอคอนแทน
    @ViewBuilder private var profileImage: some View {
        let ring = Circle().stroke(gradient, lineWidth: 4)
        if let image = NSImage(named: "Profile") {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 120, height: 120)
                .clipShape(Circle())
                .overlay(ring)
        } else {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .frame(width: 120, height: 120)
                .foregroundStyle(gradient)
                .overlay(ring)
        }
    }
}
