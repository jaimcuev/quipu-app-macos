# EGM Drift Report — 2026-11-13

Scope: the 10 contract files written by `egm-bootstrap` on 2026-11-13. Each contract was compared with the current source in both directions:

- **[Wrong]**: the contract says something the code contradicts. Fix these first.
- **[Gap]**: the code has behaviour or public symbols that the contract leaves out.

Items marked **(code)** may be worth a code change too, not just a doc fix.

**Status (2026-11-13):** every [Wrong] item below has been fixed in its contract file. For the two **(code)** items, the contracts now describe the code's actual behavior. The iOS `failureHandler` item was then fixed in code (`resumeAfterInterruption()` now honors `hasReportedWriteFailure`); the Hugging Face / "fully offline" item remains open. The [Gap] items are still open.

## README.md (root blueprint sections)

- [Wrong] Global Side Effects lists the child process `bobshell`. The executable is `bob`, found by `RuntimeDiagnosticsService.bobExecutableURL` and run as `bob run --format json …` (`Quipu/Services/RuntimeDiagnosticsService.swift:174-201`, `Quipu/Services/ProcessingServices.swift:476`). `bobshell` only appears in an error string.
- [Wrong] Global Invariants says an iCloud inbox recording is removed "only after `LocalMeetingRepository.adopt` succeeds". `inbox.remove` also runs when `adopt` returns `nil`, which means the session already exists on the Mac (`Quipu/Services/ICloudInboxImporter.swift:31-35`). Reword this as "after adopt succeeds or the session already exists".
- [Gap] Global Side Effects omits Hugging Face network access. Pyannote's `Pipeline.from_pretrained` can download the model (`Quipu/Services/LocalPyannoteDiarizationService.swift:191`).

## Quipu/README.md

- [Wrong] Side Effects says `model.launch()` recovers interrupted sessions. Recovery runs inside `reload()`, guarded by `hasRecoveredInterruptedSessions`. `launch()` starts the watcher and also runs an immediate `importFromICloud()`, but only when `importsFromICloud` is true (`Quipu/ViewModels/AppModel.swift:551-553,588-592`).
- [Gap] Each scene is wrapped in `LocalizedContent { … .environmentObject(model) }` (`QuipuApp.swift:11-13,56-58,62-64`).
- [Gap] Undocumented scene details:
  - `SidebarCommands()` (`QuipuApp.swift:18`).
  - The `CommandMenu` title "Reunión" (`QuipuApp.swift:20`).
  - The `MenuBarExtra` icon switches between `record.circle.fill` and `waveform`, with `.menuBarExtraStyle(.menu)` (`QuipuApp.swift:66,68`).
  - `.defaultSize(width: 1_050, height: 680)` (`QuipuApp.swift:16`).
- [Gap] The mute commands are also disabled unless that source's status is `.recording` or `.muted` (`QuipuApp.swift:44,50`).
- [Gap] `ContentView` declares Cmd-I and Cmd-N a second time on its toolbar and recording controls (`ContentView.swift:107,936`).
- [Gap] Missing private `ContentView` types:
  - Views: `ProjectContextProviderSheet` and `ProjectContextSectionsSheet`.
  - Enums: `ProjectSidebarSelection`, `ProjectWorkspacePage` and `SessionFilter` (`ContentView.swift:334,494,562,600,770`).
- [Gap] `ContentView` presents `StartRecordingSheet` via `$model.isPresentingRecordingSetup` (`ContentView.swift:123`). It also calls model methods that persist data:
  - `rename`, `createProject`, `updateProject` and `delete`.
  - `retranscribe`, `move`, `refreshProjectContext` and `updateContextSections`.
  - `openFolder` and `resetError` (`ContentView.swift:128-156,293-303,483,645`).

## Quipu/Services/README.md

- [Wrong] `bobshell` is listed as a child process. The executable is `bob` (`RuntimeDiagnosticsService.swift:174-201`, `ProcessingServices.swift:476`).
- [Wrong] `MeetingProcessingPipeline.run` runs echo removal only when `sourceMode == .bothDeduplicated`. The `sourceMode` parameter is not documented (`MeetingProcessingPipeline.swift:18,40`).
- [Wrong] `start`, `append`, `commitPendingSpeech`, `finish` and `cancel` belong to `LiveTranscriptionSession` only. `LiveTranscriptionService` declares just `engineName` and `makeSession(speaker:eventHandler:)` (`TranscriptionProviders.swift:45-63`).
- [Wrong] The realtime session gives up when `failures > 6`, which is the 7th consecutive failure. While finishing, it gives up after more than 2. A connection that made progress resets the count (`ElevenLabsRealtimeTranscriptionService.swift:287-293`).
- [Wrong] `CGRequestScreenCaptureAccess` is called in `SystemAudioCaptureService.requestPermission()`, not in `startRecording`. `startRecording` only preflights and throws `screenRecordingDenied` (`SystemAudioCaptureService.swift:16,20-21`).
- [Wrong] `importReady` also removes the inbox copy when `adopt` returns `nil` because the session already exists (`ICloudInboxImporter.swift:31-35`).
- [Gap] The pyannote statuses also include `.noSpeakersDetected` (non-zero exit, or missing or empty output) and `.applied` (`LocalPyannoteDiarizationService.swift:95-106`).
- [Gap] Missing disk side effects:
  - `SystemAudioCaptureService` writes a fragmented AAC `.m4a` (48 kHz, 2 channels, 192 kbps) (`SystemAudioCaptureService.swift:91-106`).
  - The ElevenLabs batch upload writes a temporary file, `quipu-elevenlabs-<UUID>.multipart` (`ElevenLabsTranscriptionService.swift:202-208`).
- [Gap] Missing network side effect: `diarize.py` can contact or download from Hugging Face (`LocalPyannoteDiarizationService.swift:191`). **(code)** This contradicts the source comment that diarization is "fully offline".
- [Gap] Secrets and environment variables are passed to child processes:
  - Bob gets `BOB_API_KEY` (`ProcessingServices.swift:473`).
  - Pyannote gets `HF_TOKEN` and `DYLD_LIBRARY_PATH` (`LocalPyannoteDiarizationService.swift:76-80`).
- [Gap] Whisper drops segments that are non-speech annotations (`isNonSpeechAnnotation`) or quieter than RMS 0.0018 (`isSilent`) (`ProcessingServices.swift:205-247`).
- [Gap] Undocumented members:
  - `ClaudeCLIMeetingAnalysisService.reasoningEffort = "low"`.
  - `RuntimeDiagnosticsService.codexLoginIsAuthenticated`, `bobAPIKeyAccount` and `hfTokenAccount`.
  - `LocalRuntimeStatus.podmanInstalled`.
  - The probe commands `codex login status`, `claude auth status` and `bob --version` (`RuntimeDiagnosticsService.swift:135,148,216-241,258`).

## Quipu/ViewModels/README.md

- [Wrong] The live override is applied in `makeLiveTranscriptionService(options:)`, not in `transcriptionService(options:)`. It applies only when `options.liveTranscriptionProvider` is set and supports live transcription, and it skips the `allowsLiveTranscription` gate (`AppModel.swift:782-786`).
- [Wrong] "Long-running work goes through `withCancellableTask`" is too broad. `cancelProcessing()` cannot cancel:
  - The re-encode in `merge(_:with:)` (`AppModel.swift:1011-1026`).
  - Live-question tasks (`liveQuestionTasks`, `:862`).
  - iCloud import (`:566`).
- [Gap] Crash recovery also clears legacy `errorMessage` values on `.completed` sessions and deletes processing leftovers in the other session folders (`AppModel.swift:1644-1649,1686-1688`).
- [Gap] Missing published state: `captureSilenceWarning` and `isPresentingRecordingSetup` (`:148,151`). Also missing is `silenceAlertThreshold = 60` s (`:237,1759-1779`).
- [Gap] Missing non-private members:
  - `sessionsRevision` and `RecordingPhase`.
  - `elapsedTimer`, `audioLevels`, `liveTranscript` and `elapsed`.
  - `defaultRecordingOptions`.
  - `selectedSession`, `selectedProject` and `project(for:)`.
  - `isRecording`, `recordingSessionID`, `isBusy`, `microphonePermissionGranted` and `screenPermissionGranted` (`:126-523`).
- [Gap] Overloads not shown:
  - `regenerateReport(_:record:provider:)` and `regenerateReport(_:)`.
  - `exportReport(_:)` and `exportReport(_:from:)`.
  - `printReport(_:)` and `printReport(_:from:)`.
  - `copyReport(_:)` and `copyReport(_:from:)` (`:1122,1174,1475-1506`).
- [Gap] Missing disk and persistence side effects:
  - `importAudio()` shows an `NSOpenPanel` and copies the file to `imported-audio.<ext>` (`:1196,1219-1230`).
  - `merge` writes `merged-microphone.wav` and `merged-system-audio.wav` (`:1013-1026`).
  - `ReportTemplateStore`, `ProjectStore.persist` and `ProjectContextStore.persist` (`:347-459,1534-1540`).
- [Gap] After `processSession`, `refreshProjectContext` runs automatically, an AI provider call, when the project already has a context (`:1314-1318`).
- [Gap] The `failureHandler` set up in `init` marks the source `.failed` and sets `alertMessage` (`:296-316`).

## Quipu/Views/README.md

- [Wrong] Start is gated by `!consentConfirmed || model.phase == .preparing`, not by `transcriptionIsReady` (`StartRecordingSheet.swift:134`). Lines 174-175 only feed the readiness banner. The consent checkbox is not documented.
- [Wrong] `LiveTranscriptPanel` sits above the tab switch, not inside the report, transcript or audio tabs (`SessionDetailView.swift:357`).
- [Gap] `MenuBarView` has more controls than documented:
  - Status labels and the silence warning.
  - Cancel processing, Review meeting, Start recording and Import audio.
  - Open Quipu and Quit.
  - System calls: `openWindow(id: "main")`, `NSApplication.activate` and `terminate` (`MenuBarView.swift:12-55`).
- [Gap] Other side effects:
  - The `NSOpenPanel` in `CustomCLISettingsFields.chooseExecutable()` (`PreferencesView.swift:323-331`).
  - The Bob and HF key fields also read `ProcessInfo` environment variables (`:927-928,981-982`).
  - `PermissionRow` calls `requestAccess` before opening Settings (`StartRecordingSheet.swift:367,383`).
- [Gap] Missing subviews:
  - `SessionDetailView`: `SessionHeader`, `AudioContent`, `TranscriptSegmentRow`, `ReportGroup`, `ProcessingStateView`, `StatusBadge`, `ReportSection` and `AudioFileRow`.
  - `PreferencesView`: `SettingsSection`, `SettingsSidebar`, `TemplateDetailView`, `SimpleStatusRow` and `ProviderStatusRow`.
  - `StartRecordingSheet`: `RecordingReadinessBanner`, `RecordingSheetHeader`, `RuntimeSummary` (calls `refreshRuntimeStatus()`) and `PermissionsSummary`.
- [Gap] Model calls that persist data are under-listed:
  - Undo and redo, renameSpeaker(s), retranscribe, move, rename, regenerateReport and deleteReport.
  - save and delete for report templates.
  - The preference bindings in `PreferencesView`.
  - Pasteboard and Finder calls through the model (`SessionDetailView.swift:48-623`, `PreferencesView.swift:224-812`).
- [Gap] `TranscriptContent` shortcuts Cmd-Z, Cmd-Shift-Z and Cmd-C (`SessionDetailView.swift:930-941`).

## QuipuMobile/README.md

- [Gap] The entitlements also set `com.apple.developer.ubiquity-container-identifiers` (`QuipuMobile.entitlements:13-16`).
- [Gap] `stop()` also sets `duration` and `.readyToProcess`, saves, then calls `reload()` and `sync()`. Stopping therefore starts the upload (`MobileModel.swift:114-128`).
- [Gap] `delete(_:)` removes the iCloud copy first. If that fails, the local copy stays and the error is shown in `alertMessage` (`MobileModel.swift:136-148`).
- [Gap] `MobileModel` is injected with `.environmentObject`, and the views read it through `@EnvironmentObject` (`QuipuMobileApp.swift:10`, `RecordingsView.swift:4,125,172`).
- [Gap] `MobileModel.init()` wires `failureHandler`, which sets `alertMessage` mid-recording, and `levelHandler` (`MobileModel.swift:59-69`).
- [Gap] "New recording" is disabled while `isStarting`. The delete confirmation text depends on `.delivered` (`RecordingsView.swift:81-83,163`).

## scripts/README.md

No drift detected.

## Shared/README.md

- [Wrong] `.id(...)` uses the raw stored preference string, not the resolved `AppLanguage` (`LocalizedContent.swift:13`).
- [Wrong] `migrateSandboxSessionsIfNeeded` is a private method whose body is guarded by `#if os(macOS)`. It is a weak example of platform guarding (`LocalMeetingRepository.swift:231-255`).
- [Gap] `LocalizedContent.content` (the init parameter, a `@ViewBuilder`) is undocumented (`LocalizedContent.swift:8`).
- [Gap] The Services index omits `AudioCaptureStatus`, `DiarizationResult`, `CaptureSource`, `AudioLevels`, `RecordingAudioLevels` and `CaptureError`.

## Shared/Models/README.md

- [Wrong] "Every other type … is a pure value type with no I/O" is false. Localized labels read `UserDefaults` and `Bundle.main` through `AppLanguage.current` and `AppLanguage.bundle`. Examples are `TranscriptSourceMode.title` and `MeetingSession.Status.label`; `Date.appFormatted` and `MeetingReport.markdown` do the same (`MeetingModels.swift:14-56,190-236,566`, `RecordingOptions.swift:21-76`, `AppLanguage.swift:51-52`).
- [Wrong] `ProjectStore.persist` filters on `isDefault`, but `load()` de-duplicates by `defaultID`. The two use different rules (`ProjectModels.swift:147,155`).
- [Gap] `MeetingReport.init(from:)` rebuilds legacy sections with Spanish titles, while the legacy initializer uses English. It also defaults `participants` to `[]` (`MeetingModels.swift:467-523`).
- [Gap] Legacy `reportRecords` also set `templateID: nil`, `templateName: "General report"` and the general instructions (`MeetingModels.swift:326-332`).
- [Gap] `ProjectContextStore.persist` writes pretty-printed JSON with sorted keys and flattens all groups into one newest-first array (`ProjectModels.swift:105-122`).
- [Gap] Store behaviour:
  - Injectable `init(url:fileManager:)`.
  - `persist` ignores the injected `fileManager`.
  - `load()` silently falls back on a read or decode error (`ProjectModels.swift:97-154`).
- [Gap] `ReportSectionSpec.key(from:)` folds diacritics, builds camelCase and falls back to `section<8 hex>` (`MeetingModels.swift:107-116`).
- [Gap] `MeetingSession.init` defaults to `projectID = defaultID`, `title = "New meeting"` and `.recording` (`MeetingModels.swift:277-282`).
- [Gap] `MeetingProject.isDefault` and the default project name "Default" (`ProjectModels.swift:7-39`).
- [Gap] `RecordingOptions.liveTranscriptionProvider` (default `nil`) (`RecordingOptions.swift:91`).
- [Gap] Undocumented enum cases and raw values:
  - `ReportSectionKind`.
  - `SpeakerDiarizationStatus`, where `isSuccessful` is true for `applied` and `notNeeded`.
  - `AudioFileValidationStatus`.
  - `TranscriptionLanguage` raw values `"es"`, `"en"` and `""`.
- [Gap] Undocumented fields:
  - `AppLanguage.name` and `id`.
  - `SpeakerActivityEvent`, `AudioFileValidation` and `MeetingReportRecord`.
  - `MeetingReport.engine`.
- [Gap] Undocumented formats:
  - The output of `clock`, `timestamp` and `srtTimestamp`.
  - The `markdown(transcript:)` placeholder strings (`MeetingModels.swift:553-602`).

## Shared/Services/README.md

- [Wrong] **(code)** `failureHandler` is "at most once per recording" is not true on iOS. `resumeAfterInterruption()` calls `failureHandler` directly, without checking or setting `hasReportedWriteFailure`. Each failed interruption-end or configuration-change notification reports again. This breaks the contract stated in `ServiceProtocols.swift` (`MicrophoneCaptureService.swift:133-140,164-165`).
- [Wrong] `FragmentedAudioWriter.finish()` is `async`. It also cancels when the writer status is not `.writing` (`FragmentedAudioWriter.swift:114-119`).
- [Wrong] `append(_:)` returns silently without throwing after `finish()` or for an empty buffer, even when the writer has failed (`FragmentedAudioWriter.swift:64`).
- [Wrong] `LocalMeetingRepository.save(_:)` always rewrites `metadata.json`. It also deletes the transcript files when the transcript is `nil`, and removes `report.md` and `reports/` when there are no records (`LocalMeetingRepository.swift:81-86,129-143`).
- [Wrong] `hasSafeAudioPaths` also rejects empty names. `.` and `..` are rejected only as whole names, so `mic.m4a` is allowed (`LocalMeetingRepository.swift:194-196`).
- [Gap] `outputSettings` falls back to settings without a bit rate before it returns `nil` (`FragmentedAudioWriter.swift:162`).
- [Gap] `startRecording(to:)` throws `microphoneUnavailable` when the format has a sample rate or channel count of 0. While muted, it zeroes buffers in place (`MicrophoneCaptureService.swift:42-61`).
- [Gap] `stopRecording()` does nothing when nothing is running. It also emits `levelHandler?(0)`, and `setMuted(true)` emits `levelHandler?(0)` too (`MicrophoneCaptureService.swift:74-86`).
- [Gap] `adopt(folder:)` also throws `encodingFailed` when staging validation fails. Other I/O errors pass through, and staging is always cleaned up (`LocalMeetingRepository.swift:105-119`).
- [Gap] Undocumented `LocalMeetingRepository` behaviour:
  - `init(rootURL:fileManager:)`: a `nil` root enables migration.
  - `sessions()` creates the root, migrates, caches without rescanning, and skips hidden entries.
  - `create(_:)` returns the folder URL (`LocalMeetingRepository.swift:22-62`).
- [Gap] Undocumented `ICloudInbox` behaviour:
  - `rootURL` and `init(rootURL:)`.
  - `deliver` stages in `quipu-upload-<id>`, creates `Inbox` and cleans up when `setUbiquitous` fails.
  - `isUploaded` checks top-level entries only.
  - `pendingFolders()` skips hidden entries and returns `[]` on an error (`ICloudInbox.swift:9-64`).
