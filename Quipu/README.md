# Quipu (macOS app target)

## Overview

This is the source for the macOS `Quipu` app target, a meeting recorder that does
the following:

- Captures microphone and system audio.
- Transcribes the audio, live or in batch.
- Separates speakers.
- Generates structured reports through local AI CLIs.

`QuipuApp` creates a single `AppModel` and shows it in three scenes: the main
window, Settings, and the menu bar extra. Platform-independent models, protocols,
the repository, and microphone capture live in `Shared/` at the repository root.
That code is shared with the iOS `QuipuMobile` target.

## Interface
- `QuipuApp.swift:QuipuApp` (`@main`) builds the following scenes:
  - `Window("Quipu", id: "main")` hosts `ContentView` and runs `model.launch()` in `.task`.
  - `Settings` hosts `PreferencesView`.
  - `MenuBarExtra` hosts `MenuBarView`.
  - `CommandMenu` adds New recording (Cmd-N), Import audio (Cmd-I), and, while recording, Stop (Cmd-.) plus microphone and system-audio mute (Cmd-Shift-M and Cmd-Shift-S).
- `ContentView.swift:ContentView` is a `NavigationSplitView` that holds the project sidebar, the session list (search and filter), and the detail pane. Its private subviews include `ProjectSidebar`, `ProjectWorkspaceView`, `ProjectContextDocumentView`, `NewProjectSheet`, `EditProjectSheet`, `RecordingControl`, `RecordingActivityBanner`, `RecordingPrivacyBanner`, `SessionRow`, and `WelcomeView`.
- `ContentView.swift:RenameSessionSheet`, `ContentView.swift:EmptyStateView`, and `ContentView.swift:View.quipuCard()` are shared view helpers.
- Subdirectories:
  - [Services](./Services/README.md): capture, transcription, diarization, CLI report generation, iCloud import, export, Keychain, and diagnostics.
  - [ViewModels](./ViewModels/README.md): `AppModel`, which holds the app state and orchestrates the services.
  - [Views](./Views/README.md): session detail, recording sheet, Settings, and menu bar views.
- `Assets.xcassets` (no code) and `Quipu.entitlements` are not documented as contracts.

## Invariants
- The app creates exactly one `AppModel`, with `importsFromICloud: true` and `allowsLiveTranscription: true` (`QuipuApp.swift:QuipuApp.model`). Tests and previews use the defaults (`false`), so they never import iCloud recordings or stream audio to a provider (`ViewModels/AppModel.swift:AppModel.init`).
- Import audio is disabled while `model.isBusy` is true. The Stop and mute commands appear only while `model.isRecording` is true (`QuipuApp.swift:QuipuApp.body`).
- Every CLI-backed operation can be cancelled and has a timeout (`Services/ProcessExecution.swift:runCancellable`, `Process.waitUntilExit(timeout:)`).
- Analysis prompts treat transcripts as untrusted input (`Services/ReportPromptKit.swift:ReportPromptKit.safetyPreamble`).

## Side Effects
- The language preference is stored with `@AppStorage(AppLanguage.preferenceKey)` (`QuipuApp.swift:QuipuApp.language`).
- At launch, `model.launch()` calls `reload()`, which recovers interrupted sessions once per instance (`hasRecoveredInterruptedSessions`), and checks the runtime. When `importsFromICloud` is true it also starts the iCloud inbox watcher and runs an immediate `importFromICloud()` (`ViewModels/AppModel.swift:AppModel.launch`, `AppModel.reload`).
- The rest of the side effects come from the child packages: network calls to ElevenLabs, CLI child processes, Keychain, UserDefaults, ScreenCaptureKit, session folders on disk, and iCloud. See [Services](./Services/README.md), [ViewModels](./ViewModels/README.md), and [Views](./Views/README.md).

## Verification
- Run: `scripts/check.sh test`
