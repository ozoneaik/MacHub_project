import Foundation
import SwiftUI

/// ภาษาของแอป (เลือกได้ในหน้าตั้งค่า › ทั่วไป)
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, thai, english

    /// ชื่อ key ใน UserDefaults
    static let storageKey = "appLanguage"

    var id: String { rawValue }

    /// ชื่อในเมนูเลือก — "ไทย" / "English" เขียนด้วยภาษาของตัวเองเสมอ คนอ่านอีกภาษาจะได้หาเจอ
    var menuTitle: String {
        switch self {
        case .system: L("ตามระบบ", "System default")
        case .thai: "ไทย"
        case .english: "English"
        }
    }

    /// ภาษาที่เลือกไว้ — อ่านตรงจาก UserDefaults (เรียกได้ทุกที่) / เขียนผ่าน AppSettings.language
    static var selected: AppLanguage {
        UserDefaults.standard.string(forKey: storageKey).flatMap(AppLanguage.init(rawValue:)) ?? .system
    }

    /// ภาษาที่ใช้จริง: "ตามระบบ" = ไทยถ้าภาษาแรกของเครื่องเป็นไทย ไม่งั้นอังกฤษ
    static var isThai: Bool {
        switch selected {
        case .thai: true
        case .english: false
        case .system: Locale.preferredLanguages.first?.hasPrefix("th") ?? false
        }
    }

    /// locale สำหรับจัดรูปแบบ เช่น "2 เดือนที่แล้ว" / "2 months ago"
    static var locale: Locale {
        Locale(identifier: isThai ? "th_TH" : "en_US")
    }
}

/// ข้อความ 2 ภาษา: L("ไทย", "English") → คืนตามภาษาที่เลือก
/// เขียนคู่กันตรงที่ใช้ → อ่านโค้ดแล้วรู้ทันทีว่าแต่ละภาษาขึ้นว่าอะไร
func L(_ thai: String, _ english: String) -> String {
    AppLanguage.isThai ? thai : english
}

/// เปลี่ยนภาษาแล้ววาดใหม่ทั้งหน้าทันที (ใส่ที่ root ของทุกหน้าต่าง)
/// .id เปลี่ยน = SwiftUI สร้าง view ใหม่หมด → ทุก L(...) ถูกเรียกใหม่ด้วยภาษาใหม่
private struct LanguageRefresh: ViewModifier {
    @ObservedObject private var settings = AppSettings.shared

    func body(content: Content) -> some View {
        content.id(settings.language)
    }
}

extension View {
    func refreshesOnLanguageChange() -> some View {
        modifier(LanguageRefresh())
    }
}
