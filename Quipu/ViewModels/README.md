# ViewModels (macOS)

## Overview

`AppModel` is the main `@MainActor` `ObservableObject` for the macOS app. It
coordinates the UI lifecycle and delegates recording capture, live transcription,
processing, recovery, projects, reports and transcript edits to focused coordinators.
It owns UI state, iCloud import and user preferences. It delegates to the services in
[`../Services`](../Services/README.md) and to the shared repository and models
in `Shared/`.

## Interface
- `AppModel.init` accepts injectable capture, transcription, analysis, storage and preference dependencies. `importsFromICloud` and `allowsLiveTranscription` default to `false`; `checksRuntimeOnLaunch` can be disabled for isolated UI tests.
- Published state:
  - `sessions`, `projects`, `selection`, and `selectedProjectID`.
  - `phase` (`RecordingPhase`), `captureStatus`, `processingStage` (`ProcessingStage`), `alertMessage`, and `runtimeStatus`.
  - Preferences: `analysisProvider`, `transcriptionProvider`, `liveTranscriptionProvider`, `liveTranscriptFinalization`, `transcriptionLanguage`, `keepAudioAfterProcessing`, and `customCLIConfiguration`.
  - `reportTemplates` and `projectContextHistory`.
- Lifecycle: `launch()`, `reload()`, `refreshRuntimeStatus()`, `cancelProcessing()`, and `resetError()`.
- Recording:
  - `startRecording(title:participants:projectID:options:)`, `stopRecording()`, `toggleMicrophoneCapture()`, and `toggleSystemAudioCapture()`.
  - `askLiveQuestion(_:)` and `refreshRecordingIndicators(now:)`.
- Processing: `retranscribe(_:using:)`, `importAudio()`, `merge(_:with:)`, and `mergeCandidates(for:)`.
- Reports:
  - `generateReports(_:templates:provider:)`, `regenerateReport(...)`, and `deleteReport(_:from:)`.
  - `saveReportTemplate(_:)` and `deleteReportTemplate(_:)`.
- Sessions and transcripts:
  - `delete(_:)`, `rename(_:to:)`, `renameSpeaker(in:from:to:)`, and `renameSpeakers(in:mapping:)`.
  - `editTranscriptSegment(in:id:text:)`, `undoTranscriptEdit(in:)`, `redoTranscriptEdit(in:)`, `canUndoTranscript(in:)`, and `canRedoTranscript(in:)`.
- Projects:
  - `createProject(named:clientName:)`, `updateProject(_:name:clientName:)`, and `move(_:to:)`.
  - `projectContext(for:)`, `projectContexts(for:)`, `isProjectContextCurrent(for:)`, `updateContextSections(_:for:)`, and `refreshProjectContext(for:provider:)`.
- Export and clipboard: `openFolder`, `exportReport`, `exportTranscript`, `exportSubtitles`, `printReport`, `copyReport`, `copyTranscript`, `copyTranscriptSegment`, `copyText`, and `copyErrorMessage(for:)`.
- `transcriptionIsReady(for:)` and `liveTranscriptionIsReady(for:)`.
- Supporting view-model types:
  - `ProcessingStage` and `LiveQuestion`.
  - `RecordingElapsedTimer`, which is separate so its ticking does not re-render every `AppModel` observer.
  - `LiveTranscriptFeed` (live segments, partials, per-source state and usage, and questions).
- `TranscriptEditHistory` owns bounded per-session undo and redo stacks. `SessionSearchIndex` builds normalized search text off the main actor.
- `TranscriptEditingCoordinator` commits undo/redo history only after a successful save. `LiveTranscriptionCoordinator` owns live sessions and question tasks; `LiveTranscriptFeed` publishes their presentation state.

## Invariants
- `startRecording` returns early unless `phase == .idle` or the model is in a failure state. Recording fails if neither the microphone nor system audio is permitted (`AppModel.startRecording`).
- Crash recovery runs only once per instance (`hasRecoveredInterruptedSessions`). It never touches `currentSession` or `activeProcessingSessionID` (`SessionRecoveryCoordinator`). The status rules are:
  - A stale `.recording` session becomes `.readyToProcess` if its audio exists, otherwise `.failed`.
  - A stale `.processing` session becomes `.completed` if it has a transcript, `.readyToProcess` if its audio exists, otherwise `.failed`.
- Transcription, processing, and report work goes through `withCancellableTask`, so `cancelProcessing()` can cancel it. Not covered: the audio re-encode in `merge(_:with:)` (detached task), live-question tasks (`liveQuestionTasks`), and the iCloud import. Cancellation surfaces as the localized string keyed `"Cancelado por el usuario."` (`AppModel.message(for:)`).
- At most 3 report generations run in parallel (`AppModel.maxConcurrentReports` and `ReportGenerationCoordinator`); the model persists completed reports as they arrive.
- `TranscriptEditHistory` keeps undo and redo stacks separate per session, caps them at 50 steps, clears redo on a new edit, and releases both stacks when a session is deleted.
- Only one iCloud import runs at a time. Changes that arrive during an import trigger one more pass (`AppModel.importFromICloud`, `iCloudImportIsStale`).
- If a test or preview injects a service through `transcription:` or `analysis:`, it replaces the provider chosen from preferences (`AppModel.transcriptionService(options:)`, `AppModel.analysisService(for:)`). An injected `liveTranscription:` is used by `AppModel.makeLiveTranscriptionService(options:)` only when `options.liveTranscriptionProvider` is set and supports live, and it bypasses the `allowsLiveTranscription` gate.
- `SessionRecoveryCoordinator.removeProcessingLeftovers` deletes only `whisper-*-input.wav`, `whisper-*-output.json`, `whisper-*.log`, `diarize-input.wav`, `diarize-output.json`, `diarize.log`, and `merge-*.wav`.

## Side Effects
- UserDefaults: the preference properties write through in their `didSet` blocks (`keepAudioAfterProcessing`, `analysisProvider`, `transcriptionProvider`, `liveTranscriptionProvider`, `liveTranscriptFinalization`, `transcriptionLanguage`, and `CustomCLIConfiguration.defaultsKey`).
- Persistence: `repository.create`, `save`, and `delete` on `MeetingRepository` (`Shared/Services/ServiceProtocols.swift`). The repository writes session folders and metadata.
- Disk:
  - Writes `live-transcript.json` into the session folder (`AppModel.liveTranscriptFileName`).
  - Deletes session audio after processing when `keepAudioAfterProcessing` is off (`AppModel.swift`, around line 1297).
  - Deletes processing leftovers (`removeProcessingLeftovers`).
- Timer: a 0.1s `Timer.scheduledTimer` runs while recording (`AppModel.startTimer`).
- iCloud: starts `ICloudInboxWatcher` and imports from the inbox when `importsFromICloud` is true (`AppModel.launch`).
- Indirect effects through services: audio capture, network transcription, CLI child processes, Keychain reads, pasteboard, and save panels. See [`../Services/README.md`](../Services/README.md).

## Verification
- Run: `scripts/check.sh test`
