import Foundation

/// Persists custom report templates in `UserDefaults`, merged with the built-in `.general`
/// template — split out of `AppModel` so template storage isn't entangled with recording state.
struct ReportTemplateStore {
    private static let key = "reportTemplates"
    var defaults: UserDefaults = .standard

    func load() -> [ReportTemplate] {
        guard let data = defaults.data(forKey: Self.key),
              let stored = try? JSONDecoder().decode([ReportTemplate].self, from: data) else {
            return ReportTemplate.builtIns
        }
        let builtInIDs = Set(ReportTemplate.builtIns.map(\.id))
        return ReportTemplate.builtIns + stored.filter { !$0.isBuiltIn && !builtInIDs.contains($0.id) }
    }

    func persist(_ templates: [ReportTemplate]) {
        let custom = templates.filter { !$0.isBuiltIn }
        if let data = try? JSONEncoder().encode(custom) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
