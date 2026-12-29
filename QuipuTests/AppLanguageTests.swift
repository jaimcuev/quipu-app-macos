import Foundation
import Testing
@testable import Quipu

struct AppLanguageTests {
    @Test func catalogHasCompleteTranslationsAndPreservesFormatArguments() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Shared/Resources/Localizable.xcstrings"))
        let catalog = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(catalog["sourceLanguage"] as? String == "en")
        let strings = try #require(catalog["strings"] as? [String: [String: Any]])
        let arguments = try NSRegularExpression(pattern: #"%(?:\d+\$)?(?:lld|ld|d|@|f)"#)
        func placeholders(in value: String) -> [String] {
            arguments.matches(in: value, range: NSRange(value.startIndex..., in: value)).map {
                String(value[Range($0.range, in: value)!])
            }.sorted()
        }
        func values(in object: Any) -> [String] {
            guard let dictionary = object as? [String: Any] else { return [] }
            if let unit = dictionary["stringUnit"] as? [String: Any], let value = unit["value"] as? String { return [value] }
            return dictionary.values.flatMap { values(in: $0) }
        }
        for (key, entry) in strings {
            let translations = try #require(entry["localizations"] as? [String: Any])
            for language in ["es", "en"] {
                let translation = try #require(translations[language])
                let forms = values(in: translation)
                #expect(!forms.isEmpty, "Missing translation: \(language), \(key)")
                for form in forms {
                    #expect(placeholders(in: key) == placeholders(in: form), "Format arguments: \(language), \(key)")
                }
            }
        }
    }

    @Test func englishIsTheDefaultWithoutOverridingExplicitChoices() {
        #expect(AppLanguage.resolve(preference: nil) == .english)
        #expect(AppLanguage.resolve(preference: "invalid") == .english)
        #expect(AppLanguage.resolve(preference: "es") == .spanish)
        #expect(AppLanguage.resolve(preference: "system") == .system)
        #expect(RecordingOptions().transcriptionLanguage == .english)
    }

    @Test func systemLanguageSupportsRegionalTagsAndFallbacks() {
        #expect(AppLanguage.system.languageCode(preferredLanguages: ["es-PE", "en-US"]) == "es")
        #expect(AppLanguage.system.languageCode(preferredLanguages: ["en_GB", "es"]) == "en")
        #expect(AppLanguage.system.languageCode(preferredLanguages: ["fr-FR", "en-US"]) == "en")
        #expect(AppLanguage.system.languageCode(preferredLanguages: ["fr", "de"]) == "en")
        #expect(AppLanguage.system.languageCode(preferredLanguages: []) == "en")
        #expect(AppLanguage.english.languageCode(preferredLanguages: ["es-PE"]) == "en")
    }

    @Test func bothLanguagesAreBundledAndTranslateInterfaceLabels() {
        #expect(Bundle.main.path(forResource: "es", ofType: "lproj") != nil)
        #expect(Bundle.main.path(forResource: "en", ofType: "lproj") != nil)
        #expect(String(localized: "Transcripción", bundle: AppLanguage.english.resourceBundle) == "Transcription")
        #expect(String(localized: "Conservar audio después de procesar", bundle: AppLanguage.english.resourceBundle) == "Keep audio after processing")
        #expect(String(localized: "Transcripción", bundle: AppLanguage.spanish.resourceBundle) == "Transcripción")
    }

    @Test(arguments: [1, 2])
    func reportCountsUseNativePluralRules(count: Int) {
        let english = String(localized: "Generar \(count) reportes", bundle: AppLanguage.english.resourceBundle, locale: AppLanguage.english.locale)
        let spanish = String(localized: "Generar \(count) reportes", bundle: AppLanguage.spanish.resourceBundle, locale: AppLanguage.spanish.locale)
        #expect(english == (count == 1 ? "Generate 1 report" : "Generate 2 reports"))
        #expect(spanish == (count == 1 ? "Generar 1 reporte" : "Generar 2 reportes"))
    }

    @Test func localizedMessagesPreserveRuntimeValues() {
        let vendor = "Example AI"
        let value = String(localized: "Al procesar, el audio se enviará a \(vendor).", bundle: AppLanguage.english.resourceBundle)
        #expect(value == "Audio will be sent to Example AI when you process the recording.")
    }
}

extension AppLanguageTests {
    @Test func organizationSharingMessagesAreAvailableInBothLanguages() {
        let english = AppLanguage.english.resourceBundle
        let spanish = AppLanguage.spanish.resourceBundle
        #expect(english.localizedString(forKey: "Vincular organización", value: nil, table: nil) == "Link organization")
        #expect(spanish.localizedString(forKey: "Vincular organización", value: nil, table: nil) == "Vincular organización")
        #expect(english.localizedString(forKey: "Mantener separadas", value: nil, table: nil) == "Keep separate")
        #expect(english.localizedString(forKey: "Priorizar la compartida", value: nil, table: nil) == "Prefer shared values")
        #expect(english.localizedString(forKey: "Hay varias organizaciones con ese nombre. Elige una en el menú.", value: nil, table: nil) == "Several organizations have that name. Choose one from the menu.")
        #expect(english.localizedString(forKey: "The executable must belong to your user or root and must not be writable by group or others.", value: nil, table: nil) == "The executable must belong to your user or root and must not be writable by group or others.")
        #expect(spanish.localizedString(forKey: "The executable must belong to your user or root and must not be writable by group or others.", value: nil, table: nil) == "El ejecutable debe pertenecer a tu usuario o a root y no puede ser escribible por grupo u otros.")
        #expect(english.localizedString(forKey: "Could not prepare CLI output capture.", value: nil, table: nil) == "Could not prepare CLI output capture.")
        #expect(spanish.localizedString(forKey: "Vincular organización", value: nil, table: nil) == "Vincular organización")
    }
}
