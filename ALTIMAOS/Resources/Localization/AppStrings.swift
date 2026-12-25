import Foundation

public enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case arabic = "ar"
    case english = "en"

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .arabic: return "العربية"
        case .english: return "English"
        }
    }
    public var isRTL: Bool { self == .arabic }
}

public enum AppSection: String, CaseIterable, Identifiable {
    case home
    case navigation
    case performance
    case cinema
    case music
    case connections
    case remote
    case diagnostics
    case settings

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .home: return "house.fill"
        case .navigation: return "location.north.fill"
        case .performance: return "gauge.with.needle.fill"
        case .cinema: return "film.stack.fill"
        case .music: return "music.note"
        case .connections: return "airplayvideo"
        case .remote: return "appletvremote.gen4.fill"
        case .diagnostics: return "waveform.path.ecg"
        case .settings: return "gearshape.fill"
        }
    }
}

public struct L10n {
    public let lang: AppLanguage

    public init(_ lang: AppLanguage) {
        self.lang = lang
    }

    private func t(_ ar: String, _ en: String) -> String {
        lang == .arabic ? ar : en
    }

    public var appName: String { "ALTIMA OS" }
    public var home: String { t("الرئيسية", "Home") }
    public var navigation: String { t("الملاحة", "Navigation") }
    public var performance: String { t("الأداء و HUD", "Performance & HUD") }
    public var cinema: String { t("مسرح التوقف", "Parked Cinema") }
    public var music: String { t("الموسيقى", "Music") }
    public var connections: String { t("الاتصال", "Connections") }
    public var remote: String { t("الريموت", "Remote") }
    public var diagnostics: String { t("التشخيص", "Diagnostics") }
    public var settings: String { t("الإعدادات", "Settings") }

    public var parkedOnlyWarning: String {
        t("للاستخدام فقط والسيارة متوقفة بأمان.", "For use only while safely parked.")
    }
    public var mountSafetyNote: String {
        t(
            "تنبيه سلامة: تأكد أن الآيباد لا يغطي زر الفلاشر أو أزرار التكييف قبل القيادة.",
            "Safety: Ensure the tablet does not obstruct the hazard-light button or climate controls before driving."
        )
    }
    public var parkedConfirmTitle: String {
        t("تأكيد وضع التوقف الآمن", "Confirm Parked Mode")
    }
    public var parkedConfirmButton: String {
        t("السيارة متوقفة بأمان — دخول", "Vehicle Is Safely Parked — Enter")
    }
    public var nowPlaying: String { t("قيد التشغيل", "Now Playing") }
    public var quickControls: String { t("تحكم سريع", "Quick Controls") }
    public var airplayHonestTitle: String { t("بث AirPlay (ليس CarPlay)", "AirPlay Mirror (Not CarPlay)") }
    public var directCarPlayBlocked: String {
        t("CarPlay المباشر محظور على iPadOS الرسمي", "Direct CarPlay Blocked on Stock iPadOS")
    }
    public var dayNight: String { t("نهاري / ليلي", "Day / Night") }
    public var ultraDim: String { t("تعتيم عميق", "Ultra Dim") }
    public var hudMode: String { t("وضع HUD", "HUD Mode") }
    public var voiceCmd: String { t("صوت", "Voice") }
    public var searchPlaces: String { t("ابحث عن مكان أو عنوان...", "Search place or address...") }
    public var wifiDrop: String { t("نقل أفلام عبر Wi-Fi Drop", "Wi-Fi Drop Movie Transfer") }
    public var localLibrary: String { t("المكتبة المحلية", "Local Library") }
    public var appsAndPlatforms: String { t("التطبيقات والمنصات", "Apps & Platforms") }
    public var webAndQueue: String { t("المتصفح وقائمة الانتظار", "Web & Watch Queue") }
    public var splitMode: String { t("الوضع المقسّم", "Parked Split") }
    public var kmhUnit: String { t("كم/س", "km/h") }

    public func label(for section: AppSection) -> String {
        switch section {
        case .home: return home
        case .navigation: return navigation
        case .performance: return performance
        case .cinema: return cinema
        case .music: return music
        case .connections: return connections
        case .remote: return remote
        case .diagnostics: return diagnostics
        case .settings: return settings
        }
    }
}
