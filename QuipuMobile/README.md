# QuipuMobile

## Overview

QuipuMobile is the iOS app target. It only records meetings with the iPhone
microphone. Each finished recording goes to an iCloud Drive inbox so Quipu for
Mac can pick it up for transcription and reports. No transcription happens on
the phone. The target also compiles the shared sources in
[`Shared/`](../Shared/README.md) (session models, the local repository, microphone capture,
level metering, the iCloud inbox, and localization).

## Interface

- `QuipuMobileApp.swift:QuipuMobileApp` is the `@main` SwiftUI `App`. It owns a
  `MobileModel` as a `@StateObject`, wraps `RecordingsView` in the shared
  `LocalizedContent`, and calls `MobileModel.launch()` from `.task`.
- `MobileModel.swift:MobileModel` is a `@MainActor` `ObservableObject` that
  holds the app state.
  - Published read-only state: `sessions`, `syncStates`, `isICloudAvailable`,
    `recordingStartedAt`, `isStarting`, `isMuted`. `alertMessage` is published
    and writable.
  - Computed properties: `isRecording`, `currentSessionID`, `microphoneLevel`.
  - Methods:
    - `launch()`: recovers interrupted sessions, then reloads and syncs.
    - `start(title:participants:)`: starts a new recording.
    - `stop()`: stops the current recording.
    - `toggleMute()`: mutes or unmutes the microphone.
    - `delete(_:)`: removes a recording.
    - `sync()`: hands recordings to iCloud and refreshes their states.
  - `MobileModel.recordingFileName` is `"recording.m4a"`.
- `MobileModel.swift:MobileModel.SyncState` is an enum with the cases
  `pending`, `uploading`, `waitingForMac`, and `delivered`. Each case has a
  localized `label` and an SF Symbol name in `symbol`.
- `RecordingsView.swift:RecordingsView` is the root screen. It shows the
  recording list, an iCloud-unavailable notice, a language picker that writes
  `AppLanguage.preferenceKey`, pull-to-refresh sync, swipe-to-delete with a
  confirmation dialog, and an alert bound to `alertMessage`. The file also has
  private helper views: `RecordingRow`, `RecorderBar` (timer, level meter,
  mute, and stop), and `StartRecordingSheet` (title and comma-separated
  participants).
- Configuration files (not source):
  - `Info.plist` sets `UIBackgroundModes` = `audio`.
  - `QuipuMobile.entitlements` sets the iCloud container
    `iCloud.com.morph.Quipu` with the `CloudDocuments` service.

## Invariants

- Only one recording runs at a time. `MobileModel.start(title:participants:)`
  returns early when `isRecording` or `isStarting` is true.
- Without microphone permission, no session is created.
  `MobileModel.start(title:participants:)` checks
  `microphone.requestPermission()` before it calls `repository.create`.
- The phone recording is stored as the session's "system audio" track:
  `systemAudioFileName: Self.recordingFileName`, and `systemAudioStartedAt`
  equals `startedAt`. The Mac separates speakers only on that track
  (`MobileModel.start(title:participants:)`).
- `startedAt` is set only after `microphone.startRecording` succeeds. If any
  step of start fails, the session folder is deleted (`MobileModel.start`
  catch block).
- The current recording cannot be deleted or synced:
  - `MobileModel.delete(_:)` guards `session.id != currentSession?.id`.
  - `MobileModel.sync()` filters out `currentSession`.
  - `RecordingsView` hides the delete swipe action for `currentSessionID`.
- Only sessions with `status == .readyToProcess` are uploaded
  (`MobileModel.sync()`).
- Syncs never run concurrently. A sync requested while one is running sets
  `syncIsStale`, and the running sync loops again (`MobileModel.sync()`).
- A `.uploaded` marker file in a session folder means "already handed to
  iCloud". A marked session that is no longer in the inbox is reported as
  `.delivered`, meaning the Mac took it (`MobileModel.sync(_:repository:)`,
  `uploadMarker`).
- When iCloud is unavailable, only unmarked sessions get a state (`.pending`),
  and `isICloudAvailable` becomes false (`MobileModel.sync(_:repository:)`).
- On launch, a session still in `.recording` status (not the current one) is
  closed as `.readyToProcess` with an `errorMessage` if its audio file exists.
  If the audio file is missing, the session is deleted
  (`MobileModel.recoverInterruptedSessions()`).

## Side Effects

- Microphone capture through the shared `MicrophoneCaptureService`
  (`MobileModel.start`, `stop`, `toggleMute`). With
  `Info.plist:UIBackgroundModes=audio`, recording continues in the background.
- Local disk writes through the shared `LocalMeetingRepository`:
  `create`, `save`, and `delete` of session folders, plus
  `recording.m4a` (`MobileModel.start`, `stop`, `delete`,
  `recoverInterruptedSessions`).
- iCloud Drive I/O through the shared `ICloudInbox` (`locate`, `deliver`,
  `contains`, `isUploaded`, `remove`), run on detached utility-priority tasks
  (`MobileModel.sync(_:repository:)`, `MobileModel.delete(_:)`). Deleting a
  recording also removes its copy from the iCloud inbox if the Mac has not
  taken it yet.
- `MobileModel.sync(_:repository:)` writes an empty `.uploaded` marker file
  into the session folder after a successful delivery.
- Upload failures are logged with `os.Logger` (subsystem `com.morph.Quipu`,
  category `MobileModel`). Other errors appear to the user through
  `alertMessage`.
- `RecordingsView` calls `MobileModel.sync()` each time the scene becomes
  `.active` and on pull-to-refresh. Its language picker writes
  `AppLanguage.preferenceKey` to `UserDefaults` via `@AppStorage`.

## Verification

- Run: `scripts/check.sh mobile` (builds the `QuipuMobile` scheme for the
  generic iOS Simulator with code signing disabled).
