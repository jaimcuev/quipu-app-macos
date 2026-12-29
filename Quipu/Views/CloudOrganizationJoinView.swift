import CloudKit
import SwiftUI

struct CloudJoinPresentation: Identifiable {
    let id = UUID()
    let recordID: CKRecord.ID
    let snapshot: SharedOrganizationSnapshot
    let candidates: [MeetingOrganization]
    let directories: [UUID: OrganizationDirectory]
    let projects: [MeetingProject]
}

struct CloudOrganizationJoinView: View {
    let presentation: CloudJoinPresentation
    let complete: (UUID?, [UUID: UUID], [UUID: UUID], [UUID: Set<String>], [UUID: Set<String>]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selectedOrganization: UUID?
    @State private var matches: [UUID: UUID] = [:]
    @State private var fieldMatches: [UUID: UUID] = [:]
    @State private var preferLocalFields: [UUID: Set<String>] = [:]
    @State private var resolvedFields: [UUID: Set<String>] = [:]
    @State private var reviewError: String?

    init(presentation: CloudJoinPresentation, initialSelection: UUID? = nil,
         initialMatches: [UUID: UUID] = [:],
         complete: @escaping (UUID?, [UUID: UUID], [UUID: UUID], [UUID: Set<String>], [UUID: Set<String>]) -> Void) {
        self.presentation = presentation
        self.complete = complete
        _selectedOrganization = State(initialValue: initialSelection)
        _matches = State(initialValue: initialMatches)
    }

    private var local: OrganizationDirectory? {
        selectedOrganization.flatMap { presentation.directories[$0] ?? OrganizationDirectory(id: $0) }
    }
    private var remote: OrganizationDirectory { presentation.snapshot.directory }
    private var duplicatedTargets: Bool { Set(matches.values).count != matches.count || Set(fieldMatches.values).count != fieldMatches.count }
    private var unresolvedFields: Bool {
        guard let local else { return false }
        return local.people.contains { person in
            guard let sharedID = matches[person.id], let shared = remote.people.first(where: { $0.id == sharedID }) else { return false }
            return conflicts(person, shared: shared, local: local).contains { resolvedFields[person.id]?.contains($0.id) != true }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localized("Vincular organización")).font(.title2.bold())
            if presentation.candidates.contains(where: { $0.id == presentation.snapshot.organization.id }) {
                Text(localized("Esta organización ya existe en esta Mac. Revisa sus datos para volver a conectarla. Tus proyectos y reuniones permanecen en esta Mac."))
                    .foregroundStyle(.secondary)
            } else {
                Text(localized("Recibiste una organización con un nombre similar a una que ya existe. Confirma si es la misma. Tus proyectos y reuniones permanecen en esta Mac."))
                    .foregroundStyle(.secondary)
            }
            Text(localized("Al combinar, los perfiles y campos de esta organización se compartirán con sus participantes."))
                .font(.callout).foregroundStyle(.secondary)
            Picker(localized("Organización de esta Mac"), selection: $selectedOrganization) {
                Text(localized("Selecciona una organización")).tag(UUID?.none)
                ForEach(presentation.candidates) { organization in
                    Text(presentation.candidates.count > 1 ? "\(organization.name) · \(organization.id.uuidString.prefix(8))" : organization.name)
                        .tag(Optional(organization.id))
                }
            }.accessibilityIdentifier("joinOrganizationPicker")
            .onChange(of: selectedOrganization) { _, _ in matches = [:]; fieldMatches = [:]; preferLocalFields = [:]; resolvedFields = [:] }
            if presentation.candidates.isEmpty {
                Text(localized("La organización existente ya está compartida. Sus espacios y permisos se mantienen separados.")).foregroundStyle(.orange)
            }
            if let local {
                Text(String(localized: "Personas en esta Mac: \(local.people.count) · Personas compartidas: \(remote.people.count)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.headline)
                Text(localized("Para cada persona local, elige su equivalente solo si estás seguro. Las demás se agregarán como personas independientes. Si hay datos distintos, elige el valor de cada campo; los campos vacíos se completan con el otro perfil."))
                    .font(.callout).foregroundStyle(.secondary)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !local.customFields.isEmpty {
                            Text(localized("Campos personalizados")).font(.headline)
                            Text(localized("Vincula solo los campos que tengan el mismo significado; los demás se conservarán por separado.")).font(.callout)
                            ForEach(local.customFields) { field in
                                Picker(field.name, selection: Binding<UUID?>(
                                    get: { fieldMatches[field.id] },
                                    set: { fieldMatches[field.id] = $0; preferLocalFields = [:]; resolvedFields = [:] })) {
                                        Text(localized("Conservar campo independiente")).tag(UUID?.none)
                                        ForEach(remote.customFields) { remoteField in
                                            Text(remoteField.name).tag(Optional(remoteField.id))
                                        }
                                    }
                            }
                        }
                        ForEach(local.people) { person in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(profile(person, directory: local)).textSelection(.enabled)
                                Picker(localized("Es la misma persona que"), selection: Binding<UUID?>(
                                    get: { matches[person.id] },
                                    set: { matches[person.id] = $0; preferLocalFields = [:]; resolvedFields = [:] })) {
                                    Text(localized("Mantener como persona independiente")).tag(UUID?.none)
                                    ForEach(remote.people) { shared in
                                        Text(matchLabel(person, shared: shared)).tag(Optional(shared.id))
                                    }
                                }
                                .accessibilityIdentifier("joinPerson-\(person.id.uuidString)")
                                if let selected = matches[person.id], let shared = remote.people.first(where: { $0.id == selected }) {
                                    Text(String(localized: "Perfil compartido: \(profile(shared, directory: remote))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).textSelection(.enabled)
                                    ForEach(conflicts(person, shared: shared, local: local)) { conflict in
                                        VStack(alignment: .leading) {
                                            Text(conflict.label).font(.caption.bold())
                                            Picker(conflict.label, selection: Binding<Bool?>(
                                                get: { resolvedFields[person.id]?.contains(conflict.id) == true ? (preferLocalFields[person.id]?.contains(conflict.id) == true) : nil },
                                                set: { localChoice in
                                                    guard let localChoice else { return }
                                                    var fields = preferLocalFields[person.id] ?? []
                                                    if localChoice { fields.insert(conflict.id) } else { fields.remove(conflict.id) }
                                                    preferLocalFields[person.id] = fields
                                                    resolvedFields[person.id, default: []].insert(conflict.id)
                                                })) {
                                                    Text(localized("Selecciona un valor")).tag(Bool?.none).disabled(true)
                                                    Text(String(localized: "Compartido: \(conflict.shared)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(Optional(false))
                                                    Text(String(localized: "Esta Mac: \(conflict.local)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(Optional(true))
                                                }.pickerStyle(.radioGroup)
                                        }
                                    }
                                }
                            }.padding(10).background(QuipuStyle.panel, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                if let reviewError { Text(reviewError).foregroundStyle(.orange) }
                if duplicatedTargets { Text(localized("Cada persona o campo compartido solo puede vincularse una vez.")).foregroundStyle(.orange) }
                if unresolvedFields { Text(localized("Elige un valor para cada diferencia antes de combinar.")).foregroundStyle(.orange) }
            }
            if local == nil { Spacer(minLength: 0) }
            HStack {
                Button(localized("Cancelar")) { dismiss() }.accessibilityIdentifier("cancelOrganizationJoin")
                Button(localized("Mantener separadas")) { complete(nil, [:], [:], [:], [:]); dismiss() }
                    .disabled(presentation.candidates.contains { $0.id == presentation.snapshot.organization.id })
                Spacer()
                Button(localized("Vincular y combinar")) {
                    guard let selectedOrganization, let organization = presentation.candidates.first(where: { $0.id == selectedOrganization }) else { return }
                    do {
                        _ = try OrganizationJoinPlanner.localJoin(localID: selectedOrganization, shared: presentation.snapshot,
                            organizations: [organization], projects: presentation.projects, directories: presentation.directories,
                            links: [], matches: matches, fieldMatches: fieldMatches, preferLocalFields: preferLocalFields, resolvedFields: resolvedFields)
                    } catch OrganizationJoinPlanner.JoinError.duplicateIdentity {
                        reviewError = localized("Una identidad aparece en varias organizaciones. Revisa esas personas antes de combinar.")
                        return
                    } catch OrganizationJoinPlanner.JoinError.cyclicHierarchy {
                        reviewError = localized("Las relaciones forman un ciclo. Revisa a quién reporta cada persona.")
                        return
                    } catch OrganizationJoinPlanner.JoinError.invalidManager {
                        reviewError = localized("Una persona reporta a alguien que no está en el organigrama. Corrige el organigrama antes de combinar.")
                        return
                    } catch {
                        reviewError = localized("No se pueden combinar estos datos. Revisa las coincidencias y los campos personalizados.")
                        return
                    }
                    complete(selectedOrganization, matches, fieldMatches, preferLocalFields, resolvedFields)
                    dismiss()
                }.buttonStyle(.borderedProminent).disabled(selectedOrganization == nil || duplicatedTargets || unresolvedFields)
                    .accessibilityIdentifier("confirmOrganizationJoin")
            }
        }.padding(24).frame(width: 760, height: 620, alignment: .topLeading)
            .environment(\.locale, AppLanguage.current.locale)
    }

    private func matchLabel(_ person: OrganizationPerson, shared: OrganizationPerson) -> String {
        let prefix: String
        switch OrganizationJoinPlanner.matchReason(person, shared) {
        case .email: prefix = localized("Posible coincidencia por correo: ")
        case .name: prefix = localized("Posible coincidencia por nombre: ")
        case nil: prefix = ""
        }
        return prefix + profile(shared, directory: remote)
    }

    private struct FieldConflict: Identifiable {
        let id: String
        let label: String
        let local: String
        let shared: String
    }

    private func conflicts(_ person: OrganizationPerson, shared: OrganizationPerson, local: OrganizationDirectory) -> [FieldConflict] {
        var result: [FieldConflict] = []
        func add(_ id: String, _ label: String, _ a: String, _ b: String) {
            if !a.isEmpty && !b.isEmpty && a != b { result.append(FieldConflict(id: id, label: localized(label), local: a, shared: b)) }
        }
        add("name", "Nombre", person.name, shared.name)
        add("role", "Cargo", person.role, shared.role)
        add("department", "Área", person.department, shared.department)
        add("email", "Correo", person.email ?? "", shared.email ?? "")
        add("linkedinURL", "LinkedIn", person.linkedinURL, shared.linkedinURL)
        add("notes", "Notas", person.notes, shared.notes)
        if let localManager = person.managerID, let sharedManager = shared.managerID,
           (matches[localManager] ?? localManager) != sharedManager {
            let localName = local.people.first(where: { $0.id == localManager })?.name ?? localManager.uuidString
            let sharedName = remote.people.first(where: { $0.id == sharedManager })?.name ?? sharedManager.uuidString
            result.append(FieldConflict(id: "managerID", label: localized("Reporta a"), local: localName, shared: sharedName))
        }
        let fields = Dictionary((local.customFields + remote.customFields).map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        for (id, localValue) in person.customValues {
            let mapped = fieldMatches[id] ?? id
            add("customValues.\(mapped.uuidString)", fields[mapped] ?? fields[id] ?? localized("Campo personalizado"), localValue, shared.customValues[mapped] ?? "")
        }
        return result
    }

    private func localized(_ key: String) -> String {
        AppLanguage.bundle.localizedString(forKey: key, value: key, table: nil)
    }

    private func profile(_ person: OrganizationPerson, directory: OrganizationDirectory) -> String {
        let manager = person.managerID.flatMap { id in directory.people.first { $0.id == id }?.name }
        let fields = Dictionary(directory.customFields.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let custom = person.customValues.map { "\(fields[$0.key] ?? localized("Campo")): \($0.value)" }.sorted()
        return ([person.name, person.email ?? "", person.role, person.department, person.linkedinURL,
                 manager.map { "\(localized("Reporta a")): \($0)" } ?? "", person.notes] + custom)
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
