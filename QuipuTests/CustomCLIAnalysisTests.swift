import Foundation
import Testing
@testable import Quipu

struct CustomCLIAnalysisTests {
    @Test func customCLIReceivesThePromptAndPreservesArgumentBoundaries() async throws {
        let fixture = try CLIFixture(response: #"{"resumen":"Acuerdo confirmado","tareas":["Enviar propuesta"]}"#)
        defer { try? FileManager.default.removeItem(at: fixture.folder) }
        let report = try await fixture.service.analyze(
            session: MeetingSession(title: "Llamada"),
            transcript: MeetingTranscript(segments: [TranscriptSegment(
                startTime: 0, endTime: 1, speaker: "Ana", text: "Enviaré la propuesta."
            )], engine: "Prueba"),
            template: fixture.template
        )
        let prompt = try String(contentsOf: fixture.inputURL, encoding: .utf8)
        #expect(prompt.contains("Enviaré la propuesta."))
        #expect(prompt.contains("Resume el acuerdo."))
        #expect(prompt.contains("\"required\":[\"resumen\",\"tareas\"]"))
        #expect(report.sections.first?.text == "Acuerdo confirmado")
        #expect(report.sections.last?.items == ["Enviar propuesta"])
        #expect(report.engine == String(localized: "CLI personalizado · \("sh")", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
    }

    @Test(arguments: [
        "sin JSON",
        #"{"resumen":"Falta la lista"}"#,
        #"{"resumen":"Bien","tareas":[7]}"#,
        #"{"resumen":[],"tareas":[]}"#,
        #"{"resumen":"Bien","tareas":[],"extra":true}"#
    ])
    func customCLIRejectsMalformedOrIncompleteReports(response: String) async throws {
        let fixture = try CLIFixture(response: response)
        defer { try? FileManager.default.removeItem(at: fixture.folder) }
        await #expect(throws: CustomCLIMeetingAnalysisService.CLIError.self) {
            try await fixture.service.analyze(
                session: MeetingSession(),
                transcript: MeetingTranscript(segments: [], engine: "Prueba"),
                template: fixture.template
            )
        }
    }

    @Test func customCLIRejectsMissingExecutablesAndDirectories() {
        #expect(CustomCLIConfiguration().validationMessage != nil)
        #expect(CustomCLIConfiguration(executablePath: "/does-not-exist/quipu").validationMessage != nil)
        #expect(CustomCLIConfiguration(executablePath: "/private/tmp").validationMessage != nil)
        #expect(CustomCLIConfiguration(executablePath: "/bin/sh").validationMessage == nil)
    }

    @Test func customCLIRejectsGroupOrWorldWritableExecutables() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Quipu CLI Trust \(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let scriptURL = folder.appendingPathComponent("writable.sh")
        try Data("#!/bin/sh\n".utf8).write(to: scriptURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o777], ofItemAtPath: scriptURL.path)
        #expect(CustomCLIConfiguration(executablePath: scriptURL.path).validationMessage != nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)
        #expect(CustomCLIConfiguration(executablePath: scriptURL.path).validationMessage == nil)
    }
}

private struct CLIFixture {
    let folder: URL
    let inputURL: URL
    let service: CustomCLIMeetingAnalysisService
    let template = ReportTemplate(name: "Prueba", instructions: "Resume el acuerdo.", sections: [
        ReportSectionSpec(key: "resumen", title: "Resumen", kind: .text),
        ReportSectionSpec(key: "tareas", title: "Tareas", kind: .list)
    ])

    init(response: String) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("Quipu CLI Tests \(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        inputURL = folder.appendingPathComponent("captured prompt.txt")
        let outputURL = folder.appendingPathComponent("literal $argument response.json")
        let scriptURL = folder.appendingPathComponent("adapter script.sh")
        try Data(response.utf8).write(to: outputURL)
        try Data("/bin/cat > \"$1\"\n/bin/cat \"$2\"\n".utf8).write(to: scriptURL)
        service = CustomCLIMeetingAnalysisService(configuration: CustomCLIConfiguration(
            executablePath: "/bin/sh",
            argumentsText: [scriptURL.path, inputURL.path, outputURL.path].joined(separator: "\n")
        ))
    }
}
