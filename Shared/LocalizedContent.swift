import SwiftUI

/// Rebuild the presentation when the language changes while keeping the app's model alive.
/// Launch tasks belong outside this wrapper, so changing language never restarts capture,
/// imports or processing. Native SwiftUI labels also receive the selected locale.
struct LocalizedContent<Content: View>: View {
    @AppStorage(AppLanguage.preferenceKey) private var language = AppLanguage.spanish.rawValue
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .environment(\.locale, (AppLanguage(rawValue: language) ?? .spanish).locale)
            .id(language)
    }
}
