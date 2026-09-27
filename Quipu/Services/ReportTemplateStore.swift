import Foundation

/// Persists custom report templates in `UserDefaults`, merged with the built-in `.general`
/// template — split out of `AppModel` so template storage isn't entangled with recording state.
struct ReportTemplateStore {
    private static let key = "reportTemplates"

    func load() -> [ReportTemplate] {
        guard let data = UserDefaults.standard.data(forKey: Self.key),
              let stored = try? JSONDecoder().decode([ReportTemplate].self, from: data) else {
            return [.general]
        }
        return [.general] + stored.filter { !$0.isBuiltIn && $0.id != ReportTemplate.general.id }
    }

    func persist(_ templates: [ReportTemplate]) {
        let custom = templates.filter { !$0.isBuiltIn }
        if let data = try? JSONEncoder().encode(custom) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
