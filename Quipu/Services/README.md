# Services (macOS)

## Overview

macOS-only service implementations behind the protocols declared in
`Shared/Services/ServiceProtocols.swift` (`AudioCaptureService`,
`TranscriptionService`, `SpeakerDiarizationService`, `MeetingAnalysisService`,
`MeetingRepository`). This directory covers system-audio capture, batch and live
transcription (local whisper-cli, ElevenLabs Scribe), local pyannote diarization,
report generation through external AI CLIs (Codex, Claude, IBM Bob, custom), the
post-recording processing pipeline, iCloud inbox import, export, Keychain storage,
and runtime diagnostics. `AppModel` in `../ViewModels/` consumes these services.

## Interface

### Pipeline and process plumbing
- `MeetingProcessingPipeline.swift:MeetingProcessingPipeline.run(...)` runs transcribe (skipped when `pretranscribed` is supplied), then capture-offset alignment, echo removal (only when `sourceMode == .bothDeduplicated`), diarization, and activity-based speaker attribution. It returns `MeetingProcessingResult`.
- `ProcessExecution.swift:runCancellable(_:)` runs a blocking CLI body on a background queue and terminates its `Process` when the awaiting `Task` is cancelled.
- `ProcessExecution.swift:ProcessCancellationToken` (`register`, `cancel`, `wasCancelled`) and `ProcessExecution.swift:Process.waitUntilExit(timeout:)`, which throws `ProcessTimeoutError.timedOut`.

### Transcription
- `ProviderCatalog.swift:ProviderCatalog` registers macOS transcription and analysis adapters, including their factories, credentials, credential presentation and CLI diagnostic probes. Provider IDs and mode metadata remain in the shared models for both targets. Settings and runtime diagnostics iterate the registrations; `ProviderCatalogTests` checks registry completeness and live capabilities.
- An unknown saved transcription-provider ID is retained so the session can still be read and saved. Its adapter reports unavailable and throws when batch transcription is requested; it never silently selects a different engine. Batch and live readiness and factories are independent.
- `ProviderCredentials` centralizes Keychain accounts and development environment fallbacks. `ProviderFailure` classifies errors while keeping the provider's detail and preserving cancellation; live connection events retain their existing provider-specific error handling.
- `RecordingCaptureCoordinator` starts and persists each capture source. A persistence failure stops recording sources; `SessionProcessingCoordinator` validates, processes, persists and applies the chosen audio-retention policy.
- `SessionRecoveryCoordinator` restores interrupted-session states and removes only known processing leftovers, excluding sessions currently owned by the app.
- `ProjectCoordinator` validates and persists project metadata; `ProjectContextCoordinator` prepares and generates versioned context from original transcripts.
- `SessionLibraryCoordinator` persists session moves, renames, speaker renames, report deletion and session deletion. `MeetingMergeCoordinator` creates merged recordings without changing their sources; `AudioMergeService` stops reading at the input file's frame count.
- `ProcessingServices.swift:LocalWhisperTranscriptionService` (`TranscriptionService`) shells out to whisper-cli. Errors: `LocalWhisperError`. When the dictionary has terms, they are passed as `--prompt` with `--carry-initial-prompt`.
- `ProcessingServices.swift:MockTranscriptionService` and `ProcessingServices.swift:PassthroughDiarizationService` are test and preview stand-ins.
- `ElevenLabsTranscriptionService.swift:ElevenLabsTranscriptionService` (`TranscriptionService`) does batch upload to Scribe (`model = "scribe_v3"`).
- `ElevenLabsTranscriptionService.swift:ElevenLabsAPI` provides `apiKeyAccount`, `isConfigured`, `apiKey(keychain:)`, `Failure`, and `errorDetail(from:)`.
- `ElevenLabsTranscriptionService.swift:ScribeSegmentBuilder.segments(...)` and `speakerNamer(defaultSpeaker:diarized:)` build segments from `ScribeWord`.
- `TranscriptionProviders.swift:LiveTranscriptionService` is a protocol (`engineName`, `makeSession(speaker:eventHandler:)`). `TranscriptionProviders.swift:LiveTranscriptionSession` is a protocol (`start`, `append`, `commitPendingSpeech`, `finish`, `cancel`). Related types: `LiveTranscriptEvent`, `LiveTranscriptionState`, `LiveTranscriptionOutcome`, and `PCM16StreamConverter`.
- `ElevenLabsRealtimeTranscriptionService.swift:ElevenLabsRealtimeTranscriptionService.makeSession(speaker:eventHandler:)` returns an `ElevenLabsRealtimeSession`. Related types: `ScribeRealtimeMessage` and `RealtimeTranscriptAccumulator`.
- `VoiceGatedLiveTranscription.swift:VoiceGatedLiveTranscriptionSession` (`Role.microphone` / `.systemAudio`) wraps an inner live session. It is supported by `VoiceActivityDetector`, `EchoSuppressor`, `EchoReference`, and `StreamTimeline`.

### Diarization and attribution
- `LocalPyannoteDiarizationService.swift:LocalPyannoteDiarizationService` (`SpeakerDiarizationService`).
- `ActivityBasedSpeakerAttributionService.swift:ActivityBasedSpeakerAttributionService.apply(...)`.

### Report generation
- `ReportGenerationCoordinator.swift:ReportGenerationCoordinator` runs report requests with bounded concurrency, delivers completed records in template order, and reports individual failures or cancellation. The caller persists each progress update.
- `ProcessingServices.swift:CodexCLIMeetingAnalysisService` (`model`, `reasoningEffort`, `analysisTimeout = 600`), `ProcessingServices.swift:ClaudeCLIMeetingAnalysisService`, and `ProcessingServices.swift:BobShellMeetingAnalysisService`. All three conform to `MeetingAnalysisService`.
- `CustomCLIMeetingAnalysisService.swift:CustomCLIMeetingAnalysisService` and `CustomCLIConfiguration.load()` (`defaultsKey = "customCLIConfiguration"`).
- `ReportPromptKit.swift:ReportPromptKit` provides `safetyPreamble`, `liveQuestionTemplate(question:projectContext:)`, `sectionsDescription(_:)`, and `jsonSchemaData(for:pretty:)`.
- `ReportTemplateStore.swift:ReportTemplateStore` provides `load()` and `persist(_:)`.

### Audio, I/O, and system integration
- `SessionAudioInspector` validates saved audio files and selects usable tracks for the requested source mode. It is shared by recording finalization, import, merging, and processing through `AppModel`.
- `SystemAudioCaptureService.swift:SystemAudioCaptureService` (`AudioCaptureService`) provides `requestPermission`, `startRecording(to:)`, `stopRecording`, and `setMuted`.
- `AudioMergeService.swift:AudioMergeService.merge(_:outputURL:)` and `AudioPreparationService.swift:AudioPreparationService.prepare(inputURL:outputURL:)`.
- `ICloudInboxImporter.swift:ICloudInboxImporter.importReady()` and `ICloudInboxImporter.swift:ICloudInboxWatcher.start(onChange:)`.
- `ReportExportService.swift:ReportExportService` provides `exportReport`, `exportTranscript`, `exportSubtitles`, `printReport`, the `copy*` methods, and `openFolder`.
- `KeychainService.swift:KeychainService` (default service `"com.jcueva.Quipu"`) provides `containsValue`, `string`, `set`, and `removeValue`.
- `RuntimeDiagnosticsService.swift:RuntimeDiagnosticsService` provides `check()`, `commandEnvironment(for:)`, the `*ExecutableURL()` locators, `whisperModelURL()`, `pyannotePythonURL()`, `bobAPIKey()`, and `hfToken()`. `check()` returns `LocalRuntimeStatus`.

## Invariants
- Every CLI-backed service (whisper, codex, claude, bob, pyannote, custom) runs through `runCancellable` so UI cancellation terminates the child process (`ProcessExecution.swift:runCancellable`, `ProcessCancellationToken.register`).
- External processes are bounded by `Process.waitUntilExit(timeout:)`. The timeouts are `LocalWhisperTranscriptionService.transcriptionTimeout = 1_800`, `LocalPyannoteDiarizationService.timeout = 1_800`, and `CodexCLIMeetingAnalysisService.analysisTimeout = 600`. Claude, Bob, and custom CLI also use `analysisTimeout`. The diagnostics probe uses 15s (`RuntimeDiagnosticsService.swift:providerState`).
- Every analysis prompt includes `ReportPromptKit.safetyPreamble` verbatim. It treats the transcript as untrusted data.
- Diarization is optional. `LocalPyannoteDiarizationService.diarizeLocally` returns the original transcript with a status (`.notNeeded` / `.unavailable` / `.failed`) instead of throwing. The only error it throws is cancellation.
- `MeetingProcessingPipeline.removingEchoedMicrophoneSegments` drops a microphone segment only when all three conditions hold:
  - The segment has at least 3 words.
  - A system segment starts within 2.5s of it.
  - The two segments have at least 80% word-set overlap.
  When a match is found, the system copy is kept.
- `ICloudInboxImporter.importReady` imports a recording only after its metadata and all audio files are downloaded. It removes the recording from iCloud only after `repository.adopt(folder:)` succeeds or returns `nil` because the session already exists locally; if `adopt` throws, the inbox copy is kept.
- `LocalWhisperTranscriptionService` rejects a model file of 100 MB or less with `LocalWhisperError.incompleteModel`.
- Secrets are read from the Keychain first, then from the environment variable of the same name (`ElevenLabsAPI.apiKey`, `RuntimeDiagnosticsService.bobAPIKey`, `RuntimeDiagnosticsService.hfToken`).
- `ElevenLabsRealtimeSession` caps buffered offline audio at `maxPendingBytes` (3 min) and replay audio at `maxReplayBytes` (30s). It gives up when consecutive failures exceed `maxConsecutiveFailures = 6` (the 7th failure), or exceed 2 while finishing; a connection that made progress resets the count.

## Side Effects
- Network:
  - HTTPS upload to `https://api.elevenlabs.io/v1/speech-to-text` (`ElevenLabsTranscriptionService.transcribe`, timeout 1_800s).
  - WebSocket to `wss://api.elevenlabs.io/v1/speech-to-text/realtime` (`ElevenLabsRealtimeSession`, `URLSession.shared.webSocketTask`).
- Child processes: whisper-cli, `codex`, `bob` (located by `RuntimeDiagnosticsService.bobExecutableURL`), the custom CLI, and the pyannote venv `python3` (`Process()` in `ProcessingServices.swift`, `CustomCLIMeetingAnalysisService.swift`, `LocalPyannoteDiarizationService.swift`, and `RuntimeDiagnosticsService.swift`).
- Disk:
  - Analysis services create temporary folders (`Quipu-Claude-*`, `Quipu-Bob-*`, and similar) under `FileManager.temporaryDirectory` and delete them in `defer`.
  - Whisper, pyannote, and merge write intermediate files (`whisper-*`, `diarize-*`, `merge-*.wav`) next to the session audio. They delete these in `defer`, and `SessionRecoveryCoordinator.removeProcessingLeftovers` deletes any that remain.
  - `LocalPyannoteDiarizationService.writeScriptIfNeeded` writes `~/Library/Application Support/Quipu/pyannote-venv/diarize.py`.
  - `ReportExportService` writes files the user picks in `NSSavePanel`.
- Keychain: `KeychainService` (`SecItemAdd`, `SecItemUpdate`, `SecItemDelete`).
- UserDefaults:
  - `ReportTemplateStore` (`"reportTemplates"`).
  - `CustomCLIConfiguration.load` (`"customCLIConfiguration"`).
  - `RuntimeDiagnosticsService` executable path overrides (`whisperExecutablePath`, `whisperModelPath`, `codexExecutablePath`, `claudeExecutablePath`, `bobExecutablePath`).
- System:
  - ScreenCaptureKit audio capture (`SystemAudioCaptureService.startRecording`, which only preflights with `CGPreflightScreenCaptureAccess` and throws `screenRecordingDenied`) and the screen-recording permission request (`SystemAudioCaptureService.requestPermission`, `CGRequestScreenCaptureAccess`).
  - `NSPasteboard`, `NSPrintOperation`, and `NSWorkspace.activateFileViewerSelecting` (`ReportExportService`).
- iCloud:
  - `startDownloadingUbiquitousItem` and `inbox.remove` (`ICloudInboxImporter`).
  - An `NSMetadataQuery` on the ubiquitous data scope (`ICloudInboxWatcher.start`).

## Verification
- Run: `scripts/check.sh test`
