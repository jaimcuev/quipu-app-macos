# Views (macOS)

## Overview

SwiftUI screens for the macOS app: the session detail (reports, transcript, and
audio tabs), the recording setup sheet, the Settings window, and the menu bar
extra. Views read `AppModel` (from [`../ViewModels`](../ViewModels/README.md))
through `@EnvironmentObject` and send user actions to its methods. The only
system state they change directly is listed under Side Effects.

## Interface

- `StartRecordingSheet` shows a dismissible first-recording guide until the user dismisses it or successfully starts a recording. Permission indicators refresh when the scene becomes active again. The sheet states the destination of both live and cloud batch audio when applicable.
- `SessionDetailView.swift:SessionDetailView(session:)` has tabs `DetailTab.report`, `.transcript`, and `.audio`. `LiveTranscriptPanel` is shown above the tab switch, outside the tabs. Private subviews include `ReportContent`, `TranscriptContent`, `TranscriptSegmentEditor`, `SpeakerManagerSheet`, `MergeRecordingPickerSheet`, `TranscriptSourcePickerSheet`, and `ReportTemplatePickerSheet`.
- `StartRecordingSheet.swift:StartRecordingSheet` collects the title, participants, project, and `RecordingOptions`, then calls `AppModel.startRecording(...)`. It also shows readiness and permission summaries.
- `PreferencesView.swift:PreferencesView` is the Settings window. Its sections include `TranscriptionSettingsView`, `GenerativeAISettingsView`, `CustomCLISettingsFields`, `LocalSetupGuide`, `PermissionsSettingsView`, `ReportTemplatesSettingsView`, `ReportTemplateEditor`, and `LanguageSettingsView`. It also contains the secret fields `ElevenLabsAPIKeyField`, `BobAPIKeyField`, and `HFTokenField`.
- `MenuBarView.swift:MenuBarView` holds the menu bar recording controls (stop, mute microphone, mute system audio) and `RecordingElapsedLabel`.

## Invariants
- Views do not persist sessions themselves. Session mutations go through `AppModel` methods such as `SessionDetailView.swift` calling `model.generateReports`, `model.merge`, `model.delete`, and `model.editTranscriptSegment`.
- The recording sheet enables Start only when the participant-consent checkbox is ticked and `model.phase != .preparing` (`StartRecordingSheet.swift:134`). Provider readiness (`AppModel.transcriptionIsReady(for:)`) only drives the `RecordingReadinessBanner` warning; it does not disable Start.

## Side Effects
- Keychain: the API key fields write and remove secrets directly through `KeychainService` (`PreferencesView.swift:ElevenLabsAPIKeyField`, `BobAPIKeyField`, `HFTokenField`). The accounts are `ELEVENLABS_API_KEY`, `BOB_API_KEY`, and `HF_TOKEN`.
- UserDefaults: `@AppStorage("settingsSection")` and `@AppStorage(AppLanguage.preferenceKey)` (`PreferencesView.swift`).
- System:
  - `NSWorkspace.shared.open` opens the `x-apple.systempreferences` Privacy panes for the microphone and screen capture (`StartRecordingSheet.swift:PermissionRow`, `PreferencesView.swift:PermissionSettingsRow`).
  - The local setup guide is copied to `NSPasteboard` (`PreferencesView.swift:LocalSetupGuide`).

## Verification
- Run: `scripts/check.sh test`
