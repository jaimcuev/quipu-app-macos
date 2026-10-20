import Foundation

/// The interface language is independent of audio recognition and report content.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case spanish = "es"
    case english = "en"

    static let preferenceKey = "interfaceLanguage"
    var id: Self { self }

    static var current: Self {
        // Preserve the existing Spanish interface until the user chooses another language.
        Self(rawValue: UserDefaults.standard.string(forKey: preferenceKey) ?? "") ?? .spanish
    }

    var name: String {
        switch self {
        case .system: String(localized: "Idioma del sistema", bundle: Self.bundle, locale: Self.current.locale)
        case .spanish: "Español"
        case .english: "English"
        }
    }

    func languageCode(preferredLanguages: [String] = Locale.preferredLanguages) -> String {
        guard self == .system else { return rawValue }
        for language in preferredLanguages {
            if let code = language.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first,
               code == "es" || code == "en" { return String(code) }
        }
        return "es"
    }

    var locale: Locale { Locale(identifier: languageCode()) }

    var resourceBundle: Bundle {
        guard let path = Bundle.main.path(forResource: languageCode(), ofType: "lproj"),
              let bundle = Bundle(path: path) else { return .main }
        return bundle
    }

    static var bundle: Bundle { current.resourceBundle }
}

extension Date {
    func appFormatted(date: Date.FormatStyle.DateStyle, time: Date.FormatStyle.TimeStyle) -> String {
        formatted(Date.FormatStyle(date: date, time: time).locale(AppLanguage.current.locale))
    }
}
