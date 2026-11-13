# Shared

## Overview

Code compiled into both the macOS app target (`Quipu`) and the iOS target
(`QuipuMobile`). It holds the domain model (sessions, transcripts, reports,
projects, recording options, interface language), the service protocols and
their shared implementations (microphone capture, session storage, iCloud inbox),
and a SwiftUI wrapper that applies the selected interface language.

## Interface

- `LocalizedContent.swift:LocalizedContent`: a generic SwiftUI `View` wrapper. It reads
  `@AppStorage(AppLanguage.preferenceKey)`, passes the resolved `AppLanguage` locale down
  through `\.locale`, and rebuilds its content whenever the raw stored preference string changes (`.id(language)`, where `language` is the unresolved `@AppStorage` value).
- [Models](./Models/README.md): shared value types and JSON stores. Key types are
  `MeetingSession`, `MeetingTranscript`, `MeetingReport`, `ReportTemplate`,
  `MeetingProject`, `ProjectStore`, `ProjectContextStore`, `RecordingOptions`,
  `TranscriptionProvider`, and `AppLanguage`.
- [Services](./Services/README.md): the service protocols (`AudioCaptureService`,
  `TranscriptionService`, `SpeakerDiarizationService`, `MeetingAnalysisService`,
  `MeetingRepository`, `CalendarMeetingProvider`) and the shared implementations
  `MicrophoneCaptureService`, `FragmentedAudioWriter`, `AudioLevelMonitor`,
  `LocalMeetingRepository`, and `ICloudInbox`.
- `Resources`: contains only `Localizable.xcstrings`, the string catalog used by
  `String(localized:bundle:locale:)` calls throughout `Shared`. It has no source code
  and no contract file.

## Invariants

- `LocalizedContent.swift:LocalizedContent.body`: changing the language rebuilds only the
  presentation, not the app model. Launch tasks must live outside this wrapper so that a
  language change never restarts capture, imports, or processing.
- `LocalizedContent.swift:LocalizedContent.language`: defaults to
  `AppLanguage.defaultLanguage.rawValue` and is resolved through
  `AppLanguage.resolve(preference:)`, so an invalid stored value falls back to English.
- All code here must compile for both macOS and iOS. Platform-specific code is guarded
  with `#if os(...)`: for example `#if os(iOS)` audio-session handling in
  `Services/MicrophoneCaptureService.swift:MicrophoneCaptureService`, and the `#if os(macOS)` body of the
  private `Services/LocalMeetingRepository.swift:migrateSandboxSessionsIfNeeded` (a no-op on iOS).
- See the child contracts for model and service invariants.

## Side Effects

- `LocalizedContent.swift:LocalizedContent`: reads the `interfaceLanguage` key from
  `UserDefaults` through `@AppStorage`.
- Disk, iCloud, and audio-hardware side effects are documented in
  [Models](./Models/README.md) and [Services](./Services/README.md).

## Verification

- Run: `scripts/check.sh test` (runs the macOS `QuipuTests` suite)
- Run: `scripts/check.sh mobile` (builds `QuipuMobile`)
