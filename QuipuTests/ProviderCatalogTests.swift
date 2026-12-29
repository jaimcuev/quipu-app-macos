import Foundation
import Testing
@testable import Quipu

struct ProviderCatalogTests {
    @Test func diagnosticsAcceptNewRegisteredProvidersWithoutSpecialCases() async throws {
        let id = try #require(MeetingAnalysisProvider(rawValue: "synthetic-provider"))
        let adapter = ProviderCatalog.AnalysisAdapter(
            id: id, credential: nil, credentialPresentation: nil,
            cliDiagnostics: .init(locate: { _ in URL(fileURLWithPath: "/usr/bin/true") }, arguments: [],
                                  validate: { _, _, status in status == 0 }, loginCommand: "true", readyDescription: "test"),
            stateOverride: nil,
            makeService: { _ in CustomCLIMeetingAnalysisService(configuration: .init()) }
        )
        let result = await RuntimeDiagnosticsService().check(analysisAdapters: [adapter])
        #expect(result.analysisDiagnostics[id]?.state == .ready)
        #expect(result.analysisDiagnostics[id]?.executablePath == "/usr/bin/true")
        #expect(adapter.state(result, .init()) == .ready)
    }
    @Test func unavailableProviderRoundTripsAndFailsWithoutFallback() async throws {
        let id = "future-provider"
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuUnknownProvider-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        var session = MeetingSession(title: "Preserved")
        session.recordingOptions = RecordingOptions(transcriptionProvider: .unavailable(id), liveTranscriptionProvider: .unavailable("future-live"))
        _ = try await LocalMeetingRepository(rootURL: root).create(session)
        let loaded = try #require(try await LocalMeetingRepository(rootURL: root).sessions().first)
        let options = try #require(loaded.recordingOptions)
        #expect(options.transcriptionProvider.rawValue == id)
        #expect(options.liveTranscriptionProvider?.rawValue == "future-live")
        let adapter = ProviderCatalog.transcriptionAdapter(for: options.transcriptionProvider)
        #expect(!adapter.isBatchReady(.checking))
        #expect(adapter.makeLive == nil)
        do {
            _ = try await adapter.batchService(language: .english).transcribe(microphoneURL: nil, systemAudioURL: nil, duration: 0)
            Issue.record("An unavailable provider must not silently fall back")
        } catch {
            #expect(error.localizedDescription.contains(id))
        }
        try await LocalMeetingRepository(rootURL: root).save(loaded)
        let reloaded = try #require(try await LocalMeetingRepository(rootURL: root).sessions().first)
        #expect(reloaded.recordingOptions?.transcriptionProvider.rawValue == id)
    }
    @Test func everyProviderHasExactlyOneAdapterAndMatchingCapabilities() {
        let transcriptionIDs = ProviderCatalog.transcription.map(\.id)
        #expect(transcriptionIDs.count == Set(transcriptionIDs).count)
        #expect(Set(transcriptionIDs) == Set(TranscriptionProvider.allCases))
        for adapter in ProviderCatalog.transcription {
            #expect((adapter.makeBatch != nil) == adapter.id.supportsBatch)
            #expect((adapter.makeLive != nil) == adapter.id.supportsLive)
            #expect((adapter.credential != nil) == (adapter.credentialPresentation != nil))
        }
        let analysisIDs = ProviderCatalog.analysis.map(\.id)
        #expect(analysisIDs.count == Set(analysisIDs).count)
        #expect(Set(analysisIDs) == Set(MeetingAnalysisProvider.allCases))
        for adapter in ProviderCatalog.analysis {
            #expect((adapter.credential != nil) == (adapter.credentialPresentation != nil))
            #expect(adapter.cliDiagnostics != nil || adapter.stateOverride != nil)
        }
    }

    @Test func appleSpeechIsALocalBatchAndLiveProvider() {
        #expect(TranscriptionProvider.appleSpeech.rawValue == "appleSpeech")
        #expect(TranscriptionProvider.appleSpeech.supportsBatch)
        #expect(TranscriptionProvider.appleSpeech.supportsLive)
        #expect(!TranscriptionProvider.appleSpeech.isCloud)
        #expect(TranscriptionProvider.batchProviders.first == .appleSpeech)
        #expect(TranscriptionProvider.liveProviders.first == .appleSpeech)
        #expect(AppleSpeechSupport.preferredDefaultProvider == (AppleSpeechSupport.isAvailable ? .appleSpeech : .whisperLocal))
        #expect(ProviderCatalog.transcriptionAdapter(for: .appleSpeech).makeLive != nil)
        #expect(ProviderCatalog.transcriptionAdapter(for: .appleSpeech).credential == nil)
    }

    @Test func appleSpeechKeepsTheRequestedLanguageAndFallsBackForAutomatic() {
        let spanishMac = Locale(identifier: "es-MX")
        #expect(AppleSpeechSupport.requestedLocale(for: .spanish, current: spanishMac).identifier.hasPrefix("es"))
        #expect(AppleSpeechSupport.requestedLocale(for: .english, current: spanishMac).language.languageCode?.identifier == "en")
        #expect(AppleSpeechSupport.requestedLocale(for: .automatic, current: spanishMac).identifier == spanishMac.identifier)
        #expect(AppleSpeechSupport.requestedLocale(for: .catalan, current: spanishMac).language.languageCode?.identifier == "ca")
    }

    @Test func elevenLabsUsesScribeV3ModelIdentifiers() {
        #expect(ElevenLabsTranscriptionService.model == "scribe_v3")
        #expect(ElevenLabsRealtimeTranscriptionService.model == "scribe_v3_live")
        #expect(TranscriptionProvider.elevenLabs.batchModelName == "ElevenLabs")
        #expect(TranscriptionProvider.elevenLabs.liveModelName == "ElevenLabs")
        #expect(TranscriptionProvider.elevenLabs.rawValue == "elevenLabs")
    }

    @Test func existingAdaptersConstructTheExpectedServices() {
        #expect(ProviderCatalog.transcriptionAdapter(for: .whisperLocal).makeBatch?(.spanish) is LocalWhisperTranscriptionService)
        #expect(ProviderCatalog.transcriptionAdapter(for: .appleSpeech).makeBatch?(.spanish) is AppleSpeechTranscriptionService)
        #expect(ProviderCatalog.transcriptionAdapter(for: .elevenLabs).makeBatch?(.english) is ElevenLabsTranscriptionService)
        let configuration = CustomCLIConfiguration(executablePath: "/example", argumentsText: "")
        #expect(ProviderCatalog.analysisAdapter(for: .codex).makeService(configuration) is CodexCLIMeetingAnalysisService)
        #expect(ProviderCatalog.analysisAdapter(for: .claude).makeService(configuration) is ClaudeCLIMeetingAnalysisService)
        #expect(ProviderCatalog.analysisAdapter(for: .bob).makeService(configuration) is BobShellMeetingAnalysisService)
        #expect(ProviderCatalog.analysisAdapter(for: .custom).makeService(configuration) is CustomCLIMeetingAnalysisService)
        #expect(ProviderCatalog.analysisAdapter(for: .custom).state(.checking, configuration) != .ready)
    }

    @Test func providerFailuresAreClassifiedWithoutLosingCancellationOrDetail() throws {
        let rateLimit = ElevenLabsAPI.Failure.http(status: 429, detail: "quota")
        let normalized = try #require(ProviderFailure.classify(rateLimit, providerID: "elevenLabs") as? ProviderFailure)
        #expect(normalized.category == .rateLimit)
        #expect(normalized.providerID == "elevenLabs")
        #expect(normalized.localizedDescription == rateLimit.localizedDescription)
        #expect((ProviderFailure.classify(URLError(.notConnectedToInternet), providerID: "test") as? ProviderFailure)?.category == .network)
        #expect(ProviderFailure.classify(CancellationError(), providerID: "test") is CancellationError)
        #expect(ProviderFailure.classify(URLError(.cancelled), providerID: "test") is CancellationError)
    }

    @Test func credentialsUseDeclaredAccountsAndEnvironmentFallback() {
        let name = "QUIPU_TEST_\(UUID().uuidString)"
        let credential = ProviderCredential(account: name)
        #expect(!credential.isConfigured(environment: [:]))
        #expect(credential.isConfigured(environment: [name: "example"]))
        #expect(credential.value(environment: [name: "example"]) == "example")
        #expect(ProviderCatalog.transcriptionAdapter(for: .elevenLabs).credential?.account == "ELEVENLABS_API_KEY")
        #expect(ProviderCatalog.analysisAdapter(for: .bob).credential?.account == "BOB_API_KEY")
    }

    @Test func unknownAnalysisProviderFailsWithoutCrashingOrFallback() async throws {
        let provider = try #require(MeetingAnalysisProvider(rawValue: "future-analysis"))
        let adapter = ProviderCatalog.analysisAdapter(for: provider)
        #expect(adapter.state(.checking, CustomCLIConfiguration()) == .missing)
        do {
            _ = try await adapter.service(configuration: CustomCLIConfiguration()).analyze(
                session: MeetingSession(title: "Test"), transcript: MeetingTranscript(segments: [], engine: "test"), template: .general
            )
            Issue.record("Unknown analysis provider must not fall back")
        } catch {
            #expect(error.localizedDescription.contains("future-analysis"))
        }
    }

    @Test func adapterBoundaryPreservesCancellation() async {
        let service = NormalizedTranscriptionService(providerID: "test", base: CancelledTranscriptionService())
        do {
            _ = try await service.transcribe(microphoneURL: nil, systemAudioURL: nil, duration: 0)
            Issue.record("A cancelled request must not return a transcript")
        } catch {
            #expect(error is CancellationError)
        }
    }
}

private struct CancelledTranscriptionService: TranscriptionService {
    func transcribe(microphoneURL: URL?, systemAudioURL: URL?, duration: TimeInterval) async throws -> MeetingTranscript {
        throw URLError(.cancelled)
    }
}
