import Foundation

/// Validates and persists changes to project metadata without owning UI selection.
struct ProjectCoordinator {
    enum Failure: LocalizedError {
        case duplicateName
        case emptyName
        case create(String)
        case update(String)
        case sections(String)

        var errorDescription: String? {
            switch self {
            case .duplicateName: String(localized: "Ya existe un proyecto con ese nombre.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .emptyName: String(localized: "El nombre del proyecto no puede estar vacío.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .create(let detail): String(localized: "No se pudo guardar el proyecto: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .update(let detail): String(localized: "No se pudo actualizar el proyecto: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .sections(let detail): String(localized: "No se pudo guardar las secciones del proyecto: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    let store: ProjectStore

    func create(name: String, clientName: String?, projects: [MeetingProject]) throws -> (projects: [MeetingProject], selectedID: UUID)? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        guard !projects.contains(where: { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else { throw Failure.duplicateName }
        let client = clientName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let project = MeetingProject(name: name, clientName: client?.isEmpty == false ? client : nil)
        var updated = projects + [project]
        updated.sort { lhs, rhs in
            if lhs.isDefault { return true }
            if rhs.isDefault { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        do { try store.persist(updated) } catch { throw Failure.create(error.localizedDescription) }
        return (updated, project.id)
    }

    func update(_ project: MeetingProject, name: String, clientName: String?, projects: [MeetingProject]) throws -> [MeetingProject]? {
        guard !project.isDefault else { return nil }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw Failure.emptyName }
        guard !projects.contains(where: { $0.id != project.id && $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else { throw Failure.duplicateName }
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return nil }
        let client = clientName?.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = projects
        updated[index].name = name
        updated[index].clientName = client?.isEmpty == false ? client : nil
        do { try store.persist(updated) } catch { throw Failure.update(error.localizedDescription) }
        return updated
    }

    func updateSections(_ sections: [ReportSectionSpec], for project: MeetingProject, projects: [MeetingProject]) throws -> [MeetingProject]? {
        guard let index = projects.firstIndex(where: { $0.id == project.id }), !sections.isEmpty else { return nil }
        var updated = projects
        updated[index].contextSections = sections
        do { try store.persist(updated) } catch { throw Failure.sections(error.localizedDescription) }
        return updated
    }
}
