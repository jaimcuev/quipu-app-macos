# Shared Services

## Overview

Service protocols and the platform-neutral implementations used by both the
macOS (`Quipu`) and iOS (`QuipuMobile`) targets. The implementations cover
microphone capture to a crash-tolerant fragmented M4A, thread-safe audio level
tracking, the on-disk session repository, and the iCloud inbox that moves iPhone
recordings to the Mac. Platform-specific implementations of the other protocols
(transcription, diarization, analysis, calendar) are not in this directory.

## Interface

- `ServiceProtocols.swift:AudioCaptureStatus`: per-source state for `microphone` and
  `systemAudio`, using `SourceState` (`inactive`, `requestingPermission`, `recording`,
  `muted`, `unavailable`, `failed`) with a `label`.
- `ServiceProtocols.swift:AudioCaptureService`: `levelHandler`, `failureHandler`,
  `bufferHandler`, `requestPermission()`, `startRecording(to:)`, `stopRecording()`, and
  `setMuted(_:)`.
- `ServiceProtocols.swift:TranscriptionService`: `transcribe(microphoneURL:systemAudioURL:duration:)`
  returns a `MeetingTranscript`.
- `ServiceProtocols.swift:SpeakerDiarizationService`: `diarize(_:systemAudioURL:)` returns a
  `DiarizationResult` (`transcript`, `status`, `detail`, `detectedSpeakerCount`).
- `ServiceProtocols.swift:MeetingAnalysisService`: `analyze(session:transcript:template:)`
  returns a `MeetingReport`.
- `ServiceProtocols.swift:MeetingRepository`: `sessions()`, `create(_:)`, `save(_:)`,
  `delete(id:)`, `adopt(folder:)`, and `directory(for:)`.
- `ServiceProtocols.swift:CalendarMeetingProvider`: `suggestedParticipants(near:)`.
- `AudioLevelMonitor.swift:CaptureSource` (`microphone`, `systemAudio`) and `AudioLevels`.
- `AudioLevelMonitor.swift:RecordingAudioLevels`: a `@MainActor` `ObservableObject` that
  publishes `value`, changed through `update(_:)`.
- `AudioLevelMonitor.swift:AudioLevelMonitor`: provides `record(_:from:at:)`, `snapshot()`,
  `reset(_:)`, the nested `Snapshot` type, and `audibleThreshold` (`0.02`).
- `FragmentedAudioWriter.swift:FragmentedAudioWriter`: provides `init(url:sourceFormat:)`,
  `append(_:)`, `finish() async`, and `fragmentInterval` (2 s).
- `MicrophoneCaptureService.swift:MicrophoneCaptureService`: the `AudioCaptureService`
  implementation, built on `AVAudioEngine`.
- `MicrophoneCaptureService.swift:CaptureError`: `microphoneUnavailable`,
  `screenRecordingDenied`, `displayUnavailable`, and `writerFailed(String)`, each with a
  localized `errorDescription`.
- `LocalMeetingRepository.swift:LocalMeetingRepository`: an actor that implements
  `MeetingRepository` and defines `RepositoryError.encodingFailed`.
- `ICloudInbox.swift:ICloudInbox`: provides `containerIdentifier`
  (`iCloud.com.morph.Quipu`), `locate()`, `directory(for:)`, `contains(_:)`,
  `pendingFolders()`, `deliver(folder:id:)`, `isUploaded(_:)`, and `remove(_:)`.

## Invariants

- `ServiceProtocols.swift:AudioCaptureService.failureHandler`: called at most once per
  recording. `MicrophoneCaptureService` enforces this with `hasReportedWriteFailure`, checked
  and set under `audioFileLock` by both `write(_:)` and (iOS) `resumeAfterInterruption()`;
  `setAudioWriter(_:)` resets the flag.
- `ServiceProtocols.swift:AudioCaptureService.bufferHandler`: called on the capture thread.
  The buffer is valid only during the call, so consumers must copy it and must not keep it.
  While muted, the buffer contains silence.
- `FragmentedAudioWriter.swift:FragmentedAudioWriter`: not thread-safe. Callers must
  serialize `append` and `finish`. `MicrophoneCaptureService` does this with `audioFileLock`.
- `FragmentedAudioWriter.swift:FragmentedAudioWriter.append(_:)`: timestamps come from
  `framesWritten`, so the file timeline has no gaps. A buffer dropped because the input
  was not ready still advances `framesWritten`. `append` returns silently for an empty buffer
  or after `finish()`; otherwise, once the writer has failed, it throws
  `CaptureError.writerFailed`.
- `FragmentedAudioWriter.swift:FragmentedAudioWriter.finish()` (`async`): safe to call more
  than once. If no session was ever started, or the writer status is not `.writing` (for
  example after a failure), it cancels the write instead of finishing it.
- `FragmentedAudioWriter.swift:FragmentedAudioWriter.monoCopy(of:)`: output is mono
  Float32 taken from channel 0. `outputSettings(sampleRate:writer:)` caps the AAC rate at
  48 kHz and tries bit rates 64k, 48k, 32k, and 24k in that order.
- `MicrophoneCaptureService.swift:MicrophoneCaptureService.stopRecording()`: whether there
  is anything to stop depends on the writer, not on the engine, because an iOS interruption
  can stop the engine while the file is still open.
- `MicrophoneCaptureService.swift:MicrophoneCaptureService.resumeAfterInterruption()`
  (iOS): refuses to resume if the sample rate of the input route has changed, and reports
  the problem through `failureHandler`.
- `AudioLevelMonitor.swift:AudioLevelMonitor`: every access to `state` holds `lock`.
  Last-audible timestamps update only when the level is `>= audibleThreshold`.
- `LocalMeetingRepository.swift:LocalMeetingRepository.save(_:)`: always rewrites
  `metadata.json`, which never contains the transcript (`writeMetadata(_:in:)`). It compares
  the session with the in-memory cache and rewrites transcript or report files only when
  they changed; it deletes `transcript.json`/`transcript.txt` when the transcript becomes
  `nil`, and removes `report.md` and `reports/` when there are no report records.
  Before changing those files it saves the affected previous files in a hidden journal;
  a directory rename commits the save. Loading or saving a session restores any interrupted
  uncommitted save, and cleans up a committed journal without rolling it back. Audio files
  are not copied into the journal. A changed report collection backs up its report directory.
- `LocalMeetingRepository.swift:LocalMeetingRepository.loadSession(in:expectedID:)`: a
  session is skipped unless its decoded `id` matches the folder name (or `expectedID`) and
  `hasSafeAudioPaths(_:in:)` passes. That check requires each present audio file name to be
  non-empty, contain no `/` or `\`, not be exactly `.` or `..` (dots inside names such as
  `mic.m4a` are fine), not be a symlink, and resolve directly inside the session folder.
- `LocalMeetingRepository.swift:LocalMeetingRepository.adopt(folder:)`: returns `nil` when
  the session already exists, so local work is never overwritten. It throws
  `RepositoryError.encodingFailed` if the folder name does not match the id or the
  destination already exists. The copy goes to a hidden `.adopting-<id>` staging folder,
  is validated there, and is then moved into place.
- `LocalMeetingRepository.swift:LocalMeetingRepository.sessions()`: returns sessions
  newest-first by `startedAt`.
- `ICloudInbox.swift:ICloudInbox.locate()`: blocks while the iCloud container is set up,
  so it must not be called on the main thread. It returns `nil` when iCloud is unavailable.
- `ICloudInbox.swift:ICloudInbox.deliver(folder:id:)`: does nothing if `id` is already in
  the inbox. Otherwise it stages a copy in the temporary directory and moves the whole
  folder into iCloud, so the Mac never sees a partly written folder.
- `ICloudInbox.swift:ICloudInbox.pendingFolders()`: returns only folders whose names are UUIDs.

## Side Effects

- `MicrophoneCaptureService.swift:MicrophoneCaptureService.requestPermission()`: may show
  the system microphone permission prompt (`AVCaptureDevice.requestAccess(for: .audio)`).
- `MicrophoneCaptureService.swift:MicrophoneCaptureService.startRecording(to:)`: installs
  a tap on the `AVAudioEngine` input node and starts the engine. On iOS it also activates
  the `AVAudioSession` with the `.record` category and registers observers for
  interruptions and configuration changes.
- `MicrophoneCaptureService.swift:MicrophoneCaptureService.stopRecording()`: stops the
  engine, removes the tap, and finishes the file. On iOS it also deactivates the audio
  session with `.notifyOthersOnDeactivation`.
- `FragmentedAudioWriter.swift:FragmentedAudioWriter.init(url:sourceFormat:)`: deletes any
  existing file at `url`, then opens an `AVAssetWriter` that writes a fragmented `.m4a`.
- `LocalMeetingRepository.swift:LocalMeetingRepository`: reads and writes
  `Application Support/Quipu/Sessions/<uuid>/`, which holds `metadata.json`,
  `transcript.json`, `transcript.txt`, `report.md`, and `reports/<uuid>.md`. All writes
  are atomic. Stale report `.md` files are deleted. `delete(id:)` removes the whole
  session folder.
- `LocalMeetingRepository.swift:LocalMeetingRepository.loadSession(in:expectedID:)`: when
  an old session still has the transcript inside `metadata.json`, loading rewrites
  `transcript.json` and slims `metadata.json`.
- `LocalMeetingRepository.swift:LocalMeetingRepository.migrateSandboxSessionsIfNeeded()`
  (macOS, default root only): runs once. It copies sessions from the old sandbox container
  path (`~/Library/Containers/com.morph.Quipu/...`) and writes the
  `.legacy-sandbox-migration-complete` marker.
- `LocalMeetingRepository.swift:LocalMeetingRepository.logger`: logs to `os.Logger` with
  subsystem `com.morph.Quipu`.
- `ICloudInbox.swift:ICloudInbox`: reads and writes the iCloud ubiquity container
  `iCloud.com.morph.Quipu/Inbox/<uuid>/`. `deliver(folder:id:)` uses
  `FileManager.setUbiquitous`. `remove(_:)` deletes through `NSFileCoordinator`.
  `isUploaded(_:)` reads `ubiquitousItemIsUploadedKey`.

## Verification

- Run: `scripts/check.sh test` (runs the macOS `QuipuTests` suite)
- Run: `scripts/check.sh mobile` (builds `QuipuMobile`)
