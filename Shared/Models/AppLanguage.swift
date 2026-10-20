import Foundation

/// The interface language is independent of audio recognition and report content.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case english = "en"
    case spanish = "es"

    static let preferenceKey = "interfaceLanguage"
    static let defaultLanguage: Self = .english
    var id: Self { self }

    static var current: Self {
        resolve(preference: UserDefaults.standard.string(forKey: preferenceKey))
    }

    /// Keep explicit choices while giving fresh installs and invalid preferences an English default.
    static func resolve(preference: String?) -> Self {
        preference.flatMap(Self.init(rawValue:)) ?? defaultLanguage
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
        return Self.defaultLanguage.rawValue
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
