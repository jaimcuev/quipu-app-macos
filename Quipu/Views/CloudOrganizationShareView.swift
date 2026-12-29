import AppKit
import CloudKit
import SwiftUI

struct CloudSharePresentation: Identifiable {
    let id = UUID()
    let share: CKShare
    let container: CKContainer
    var legacyPayload = false
}

struct CloudConflictPresentation: Identifiable {
    let id = UUID()
    let organizationID: UUID
    let local: SharedOrganizationSnapshot
    let remote: SharedOrganizationSnapshot
    let paths: [String]
    var base: SharedOrganizationSnapshot? = nil
}

struct CloudConflictView: View {
    let conflict: CloudConflictPresentation
    let resolve: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var choice: Bool?

    private func formatted(_ snapshot: SharedOrganizationSnapshot) -> String {
        let people = Dictionary(snapshot.directory.people.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let fields = Dictionary(snapshot.directory.customFields.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        var sections = [String(localized: "Organization: \(snapshot.organization.name)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)]
        let fieldNames = snapshot.directory.customFields.map(\.name).sorted().joined(separator: ", ")
        sections.append(String(localized: "Custom fields: \(fieldNames.isEmpty ? String(localized: "None", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : fieldNames)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        for person in snapshot.directory.people.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) {
            var lines = [person.name]
            if !person.role.isEmpty { lines.append(String(localized: "Role: \(person.role)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) }
            if !person.department.isEmpty { lines.append(String(localized: "Area: \(person.department)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) }
            if let email = person.email, !email.isEmpty { lines.append(String(localized: "Email: \(email)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) }
            if !person.linkedinURL.isEmpty { lines.append("LinkedIn: \(person.linkedinURL)") }
            if let managerID = person.managerID { lines.append(String(localized: "Reports to: \(people[managerID] ?? String(localized: "Person unavailable", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) }
            for (id, value) in person.customValues.sorted(by: { $0.key.uuidString < $1.key.uuidString }) where !value.isEmpty {
                lines.append("\(fields[id] ?? String(localized: "Field unavailable", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)): \(value)")
            }
            if !person.notes.isEmpty { lines.append(String(localized: "Notes: \(person.notes)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) }
            sections.append(lines.joined(separator: "\n"))
        }
        return sections.joined(separator: "\n\n")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localized("Revisar cambios simultáneos")).font(.title2.bold())
            Text(localized(conflict.base == nil
                 ? "Elige una versión completa. La otra versión será reemplazada; revisa ambos lados antes de continuar."
                 : "Los cambios independientes se combinarán. Elige qué versión tendrá prioridad solo en los datos que entraron en conflicto."))
                .foregroundStyle(.secondary)
            Label(localized("Hay cambios en los mismos datos. Compara ambas versiones antes de elegir."), systemImage: "exclamationmark.triangle")
                .font(.callout).foregroundStyle(.orange)
            if conflict.base != nil {
                Text("\(localized("En conflicto")): \(conflict.paths.map(conflictDescription).joined(separator: ", "))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(3)
            }
            HStack(alignment: .top) {
                column(localized("This Mac"), text: formatted(conflict.local))
                column(localized("Shared on iCloud"), text: formatted(conflict.remote))
            }
            HStack {
                Button(localized("Ahora no")) { dismiss() }
                Spacer()
                Button(localized(conflict.base == nil ? "Conservar la compartida" : "Priorizar la compartida")) { choice = false }
                Button(localized(conflict.base == nil ? "Conservar la de esta Mac" : "Priorizar esta Mac")) { choice = true }.buttonStyle(.borderedProminent)
            }
        }
        .padding(24).frame(width: 850, height: 540)
        .environment(\.locale, AppLanguage.current.locale)
        .confirmationDialog(localized(conflict.base == nil ? "¿Reemplazar la otra versión completa?" : "¿Aplicar esta prioridad a los conflictos?"), isPresented: Binding(get: { choice != nil }, set: { if !$0 { choice = nil } })) {
            Button(localized(conflict.base == nil ? "Reemplazar versión" : "Combinar cambios"), role: .destructive) {
                guard let choice else { return }
                resolve(choice)
                dismiss()
            }
            Button(localized("Cancelar"), role: .cancel) { choice = nil }
        } message: {
            Text(localized(conflict.base == nil
                 ? "Esta acción reemplazará todos los datos compartidos de la otra versión."
                 : "Solo los datos en conflicto usarán la versión elegida; los demás cambios se conservarán."))
        }
    }

    private func conflictDescription(_ path: String) -> String {
        let parts = path.split(separator: ".").map(String.init)
        guard let kind = parts.first else { return path }
        if kind == "organization" { return localized("Organización") }
        guard parts.count > 1, let id = UUID(uuidString: parts[1]) else { return localized("Organigrama") }
        if kind == "people" {
            let people = conflict.local.directory.people + conflict.remote.directory.people
            let name = people.first(where: { $0.id == id })?.name ?? localized("Persona")
            guard parts.count > 2 else { return name }
            let labels = ["name": "Nombre", "role": "Cargo", "department": "Área", "email": "Correo",
                          "linkedinURL": "LinkedIn", "notes": "Notas", "managerID": "Reporta a", "customValues": "Campo personalizado"]
            return "\(name) · \(localized(labels[parts[2]] ?? parts[2]))"
        }
        if kind == "customFields" {
            let fields = conflict.local.directory.customFields + conflict.remote.directory.customFields
            return fields.first(where: { $0.id == id })?.name ?? localized("Campo personalizado")
        }
        return localized("Organigrama")
    }

    private func localized(_ key: String) -> String {
        AppLanguage.bundle.localizedString(forKey: key, value: key, table: nil)
    }

    private func column(_ title: String, text: String) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.headline)
            ScrollView { Text(text).font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                .padding(10).background(QuipuStyle.panel, in: RoundedRectangle(cornerRadius: 8))
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct CloudOrganizationShareView: View {
    let presentation: CloudSharePresentation
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "Compartir organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "Las personas invitadas podrán ver los perfiles y relaciones de esta organización. Los proyectos y las reuniones permanecen en cada Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .foregroundStyle(.secondary)
            Text(String(localized: "Todos los participantes deben actualizar Quipu para sincronizar esta organización.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.callout).foregroundStyle(.secondary)
            if presentation.legacyPayload {
                Label(String(localized: "Esta organización todavía contiene proyectos compartidos por una versión anterior. El propietario debe actualizar y sincronizar para retirarlos de iCloud.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "exclamationmark.icloud")
                    .foregroundStyle(.orange)
            }
            HStack {
                Spacer()
                Button(String(localized: "Cerrar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                CloudSharingButton(presentation: presentation).frame(width: 165, height: 28)
            }
        }.padding(24).frame(width: 480)
    }
}

private struct CloudSharingButton: NSViewRepresentable {
    let presentation: CloudSharePresentation
    func makeCoordinator() -> Coordinator { Coordinator(presentation: presentation) }
    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: String(localized: "Invite or manage…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), target: context.coordinator, action: #selector(Coordinator.share(_:)))
        button.bezelStyle = .rounded
        return button
    }
    func updateNSView(_ view: NSButton, context: Context) {
        context.coordinator.presentation = presentation
        view.title = String(localized: "Invite or manage…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
    }

    final class Coordinator: NSObject, NSCloudSharingServiceDelegate {
        var presentation: CloudSharePresentation
        private var service: NSSharingService?
        init(presentation: CloudSharePresentation) { self.presentation = presentation }
        @objc func share(_ sender: NSButton) {
            let provider = NSItemProvider()
            provider.registerCloudKitShare(presentation.share, container: presentation.container)
            guard let sharing = NSSharingService(named: .cloudSharing) else { return }
            sharing.delegate = self
            service = sharing
            sharing.perform(withItems: [provider])
        }
        func options(for cloudKitSharingService: NSSharingService, shareProvider: NSItemProvider) -> NSSharingService.CloudKitOptions {
            [.allowPrivate, .allowReadWrite, .allowReadOnly]
        }
    }
}
