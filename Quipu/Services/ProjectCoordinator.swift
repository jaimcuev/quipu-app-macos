import Foundation

/// Validates and persists changes to project metadata without owning UI selection.
struct ProjectCoordinator {
    enum Failure: LocalizedError {
        case duplicateName
        case emptyName
        case ambiguousOrganization
        case organizationChanged
        case create(String)
        case update(String)
        case sections(String)

        var errorDescription: String? {
            switch self {
            case .duplicateName: String(localized: "Ya existe un proyecto con ese nombre.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .emptyName: String(localized: "El nombre del proyecto no puede estar vacío.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .ambiguousOrganization: String(localized: "Hay varias organizaciones con ese nombre. Elige una en el menú.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .organizationChanged: String(localized: "La organización seleccionada cambió. Vuelve a elegirla en el menú.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .create(let detail): String(localized: "No se pudo guardar el proyecto: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .update(let detail): String(localized: "No se pudo actualizar el proyecto: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .sections(let detail): String(localized: "No se pudo guardar las secciones del proyecto: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    let store: ProjectStore
    var organizationStore: OrganizationStore = OrganizationStore()

    /// Compatibility for callers and project files from before organizations were explicit.
    func create(name: String, clientName: String?, projects: [MeetingProject]) throws -> (projects: [MeetingProject], selectedID: UUID)? {
        let result = try create(name: name, organizationName: nil, projects: projects)
        guard let result, let clientName else { return result }
        let value = clientName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, let index = result.projects.firstIndex(where: { $0.id == result.selectedID }) else { return result }
        var updated = result.projects
        updated[index].clientName = value
        try store.persist(updated)
        return (updated, result.selectedID)
    }

    func update(_ project: MeetingProject, name: String, clientName: String?, projects: [MeetingProject]) throws -> [MeetingProject]? {
        guard var updated = try update(project, name: name, organizationName: nil, projects: projects),
              let index = updated.firstIndex(where: { $0.id == project.id }) else { return nil }
        let value = clientName?.trimmingCharacters(in: .whitespacesAndNewlines)
        updated[index].clientName = value?.isEmpty == false ? value : nil
        try store.persist(updated)
        return updated
    }

    func create(name: String, organizationName: String?, projects: [MeetingProject], preferredOrganizationID: UUID? = nil) throws -> (projects: [MeetingProject], selectedID: UUID)? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        guard !projects.contains(where: { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else { throw Failure.duplicateName }
        let organizationID = try resolveOrganization(organizationName, preferredID: preferredOrganizationID, requirePreferred: preferredOrganizationID != nil)
        let project = MeetingProject(name: name, organizationID: organizationID)
        var updated = projects + [project]
        updated.sort { lhs, rhs in
            if lhs.isDefault { return true }
            if rhs.isDefault { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        do { try store.persist(updated) } catch { throw Failure.create(error.localizedDescription) }
        return (updated, project.id)
    }

    func update(_ project: MeetingProject, name: String, organizationName: String?, projects: [MeetingProject], preferredOrganizationID: UUID? = nil) throws -> [MeetingProject]? {
        guard !project.isDefault else { return nil }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw Failure.emptyName }
        guard !projects.contains(where: { $0.id != project.id && $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else { throw Failure.duplicateName }
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return nil }
        let organizationID = try resolveOrganization(organizationName, preferredID: preferredOrganizationID ?? project.organizationID, requirePreferred: preferredOrganizationID != nil)
        var updated = projects
        updated[index].name = name
        updated[index].organizationID = organizationID
        updated[index].clientName = nil
        do { try store.persist(updated) } catch { throw Failure.update(error.localizedDescription) }
        return updated
    }

    private func resolveOrganization(_ name: String?, preferredID: UUID? = nil, requirePreferred: Bool = false) throws -> UUID? {
        let normalized = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !normalized.isEmpty else { return nil }
        var organizations = organizationStore.load()
        if let preferred = organizations.first(where: { $0.id == preferredID && $0.name.compare(normalized, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) { return preferred.id }
        if requirePreferred { throw Failure.organizationChanged }
        let matching = organizations.filter {
            $0.name.compare(normalized, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        guard matching.count < 2 else { throw Failure.ambiguousOrganization }
        if let existing = matching.first { return existing.id }
        let organization = MeetingOrganization(name: normalized)
        organizations.append(organization)
        try organizationStore.persist(organizations)
        return organization.id
    }

    func updateSections(_ sections: [ReportSectionSpec], for project: MeetingProject, projects: [MeetingProject]) throws -> [MeetingProject]? {
        guard let index = projects.firstIndex(where: { $0.id == project.id }), !sections.isEmpty else { return nil }
        var updated = projects
        updated[index].contextSections = sections
        do { try store.persist(updated) } catch { throw Failure.sections(error.localizedDescription) }
        return updated
    }
}
