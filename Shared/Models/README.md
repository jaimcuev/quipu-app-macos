# Shared Models

## Overview

Value types and small JSON stores shared by the macOS (`Quipu`) and iOS
(`QuipuMobile`) targets. They describe meeting sessions, transcripts,
report templates and generated reports, projects with their living context,
per-recording options, and the interface language. Most types are `Codable`
and `Sendable`. Custom decoders keep data written by older app versions
readable.

## Interface

- `AppLanguage.swift:AppLanguage`: interface language (`system`, `english = "en"`,
  `spanish = "es"`). Exposes `preferenceKey` (`"interfaceLanguage"`), `defaultLanguage`
  (`.english`), `current`, `resolve(preference:)`, `languageCode(preferredLanguages:)`,
  `locale`, `resourceBundle`, and static `bundle`.
- `AppLanguage.swift:Date.appFormatted(date:time:)`: formats a date with the current app locale.
- `MeetingModels.swift:TranscriptSourceMode`: which capture tracks are used when a meeting
  is transcribed again (`systemOnly`, `microphoneOnly`, `bothDeduplicated`, `both`).
- `MeetingModels.swift:RecordingPart`: provenance entry (`id`, `title`, `duration`) for a unified meeting.
- `MeetingModels.swift:MeetingAnalysisProvider`: report CLI choice (`codex`, `claude`, `bob`, `custom`).
- `MeetingModels.swift:SpeakerActivitySource`, `SpeakerActivityEvent`: timestamped speaker
  activity from `accessibility`, `captions`, or `inferred`.
- `MeetingModels.swift:ReportSectionKind`, `ReportSectionSpec`: template section definitions.
  Includes `defaultSections`, `key(from:)`, and `uniqueKey(from:excluding:)`.
- `MeetingModels.swift:ReportTemplate`: named template with `instructions`, `isBuiltIn`, and
  `sections`. The built-in template is `ReportTemplate.general`.
- `MeetingModels.swift:MeetingReportRecord`: a generated report together with its template provenance.
- `MeetingModels.swift:SpeakerDiarizationStatus`: diarization result (`label`, `isSuccessful`).
- `MeetingModels.swift:AudioFileValidationStatus`, `AudioFileValidation`: per-file audio checks (`isUsable`).
- `MeetingModels.swift:MeetingSession`: the persisted call record, with nested `Status`
  (`recording`, `readyToProcess`, `processing`, `completed`, `failed`). Its report API is
  `reportRecords`, `addReport(_:)`, `replaceReport(_:)`, and `removeReport(id:)`.
- `MeetingModels.swift:TranscriptSegment`, `MeetingTranscript`: transcript data. `plainText`
  renders it as `[mm:ss] Speaker: text`.
- `MeetingModels.swift:ReportSectionContent`: a filled-in section. `parse(from:specs:)` builds
  sections from the analysis JSON.
- `MeetingModels.swift:MeetingReport`: a report made of `sections`, with a legacy
  7-section initializer, convenience accessors (`executiveSummary`, `topics`, `decisions`,
  `tasks`, `commitments`, `risks`, `nextSteps`), and `markdown(transcript:)`.
- `MeetingModels.swift:TimeInterval.clock`, `.timestamp`, `.srtTimestamp`: duration formatters.
- `MeetingModels.swift:TranscriptSpeaker`: speaker labels (`microphone = "You"`, `generic(_:)`,
  `isMicrophone(_:)`, `isGeneric(_:)`).
- `ProjectModels.swift:MeetingProject`: project grouping with `defaultID`, `default`,
  `clientName`, and `contextSections`.
- `ProjectModels.swift:Array<ReportSectionSpec>.projectContextDefaults`: the default living-context sections.
- `ProjectModels.swift:ProjectContextDocument`: a synthesized cross-call project context,
  with `sourceSessionIDs` recording which sessions it came from.
- `ProjectModels.swift:ProjectContextStore`: `load()` returns
  `[UUID: [ProjectContextDocument]]` and `persist(_:)` writes it.
- `ProjectModels.swift:ProjectStore`: `load()` returns `[MeetingProject]` and `persist(_:)` writes it.
- `RecordingOptions.swift:TranscriptionProvider`: stable speech-to-text identifier with built-in
  descriptions for `whisperLocal` and `elevenLabs`, retaining unknown raw IDs. Exposes
  `vendorName`, `batchModelName`, `liveModelName`, `supportsBatch`,
  `supportsLive`, `isCloud`, `batchProviders`, and `liveProviders`.
- `RecordingOptions.swift:LiveTranscriptFinalization`: what happens to a live transcript
  when recording stops (`useLive`, `reprocess`).
- `RecordingOptions.swift:TranscriptionLanguage`: `spanish`, `english`, or `automatic`.
  `code` is `nil` for automatic detection.
- `RecordingOptions.swift:RecordingOptions`: per-recording settings snapshot. Defaults:
  `whisperLocal`, `.useLive`, `.english`, and `keepAudioAfterProcessing = true`.

## Invariants

- `AppLanguage.swift:AppLanguage.resolve(preference:)`: a missing or invalid preference
  resolves to `.english`. `languageCode(preferredLanguages:)` returns only `"es"` or `"en"`
  for `.system` and falls back to `"en"`.
- `MeetingModels.swift:MeetingSession.addReport(_:)`, `replaceReport(_:)`, `removeReport(id:)`:
  each one writes the `reports` array and sets the legacy `report` field to `nil`. As a
  result, `reportRecords` never mixes the two fields.
- `MeetingModels.swift:MeetingSession.reportRecords`: returns `reports` when it is non-empty.
  Otherwise it wraps the legacy `report` in a record whose `id` is the session id.
- `MeetingModels.swift:MeetingSession.projectID`: `nil` means `MeetingProject.defaultID`,
  which is needed for sessions saved before projects existed.
- `MeetingModels.swift:ReportSectionSpec.uniqueKey(from:excluding:)`: section keys in one
  template must be unique, because a key is the JSON field the model fills in. Collisions
  get a numeric suffix starting at `2`.
- `MeetingModels.swift:ReportTemplate.init(from:)`: if `sections` is missing, decoding uses
  `ReportSectionSpec.defaultSections`. If `isBuiltIn` is missing, it defaults to `false`.
- `MeetingModels.swift:ReportTemplate.general`: has the fixed id `73A1C33D-99C6-4F65-8D29-DB4BA57194FC`.
- `MeetingModels.swift:MeetingReport.init(from:)`: if `sections` is missing, the report is
  rebuilt from the legacy flat keys (`executiveSummary`, `topics`, and so on).
  `encode(to:)` always writes `sections` and never writes the legacy keys.
- `MeetingModels.swift:ReportSectionContent.parse(from:specs:)`: the output follows the
  order and kind of `specs`. A missing or wrongly typed value becomes `""` or `[]`.
- `MeetingModels.swift:TranscriptSpeaker.isMicrophone(_:)`, `isGeneric(_:)`: both accept the
  legacy Spanish labels (`"Tú"` and `"Hablante"`).
- `ProjectModels.swift:MeetingProject.defaultID`: the fixed id
  `9F803B41-0DE4-4B22-91B7-C76B3CC6AA10`. `ProjectStore.load()` always returns
  `MeetingProject.default` first, drops any saved duplicate of it, and sorts the rest by
  name without regard to case. `ProjectStore.persist(_:)` never writes a project whose `isDefault` is true (note: `load()`
  de-duplicates by `defaultID`, `persist` filters by `isDefault`).
- `ProjectModels.swift:MeetingProject.init(from:)`: if `contextSections` is missing, it uses
  `.projectContextDefaults`, so no migration pass is needed.
- `ProjectModels.swift:ProjectContextStore.load()`: groups documents by `projectID` and sorts
  each group newest-first by `updatedAt`. `ProjectContextDocument.init(from:)` creates an
  `id` when one is missing.
- `RecordingOptions.swift:RecordingOptions`: a snapshot taken when recording starts.
  Changing settings later does not change sessions that already exist.
- `RecordingOptions.swift:TranscriptionProvider.supportsLive`: is true only when
  `liveModelName` is non-nil. `elevenLabs` is cloud-based; unknown IDs are conservatively
  treated as cloud-based and support neither batch nor live modes in this version.

## Side Effects

- `AppLanguage.swift:AppLanguage.current`: reads `UserDefaults.standard` for `interfaceLanguage`.
  `resourceBundle` loads a `.lproj` bundle from `Bundle.main`.
- `ProjectModels.swift:ProjectStore.persist(_:)`: creates the directory and atomically
  writes `Application Support/Quipu/projects.json` as pretty-printed JSON with sorted keys.
  `load()` reads that file.
- `ProjectModels.swift:ProjectContextStore.persist(_:)`: creates the directory and
  atomically writes `Application Support/Quipu/project-contexts.json` with ISO 8601 dates.
  `load()` reads that file.
- Localized labels and formatters read `UserDefaults` and `Bundle.main` through
  `AppLanguage.current` / `AppLanguage.bundle` (for example `TranscriptSourceMode.title`,
  `MeetingSession.Status.label`, `TranscriptionLanguage.name`, `Date.appFormatted`,
  `MeetingReport.markdown(transcript:)`). Apart from these reads and the two stores, the
  types here do no I/O.

## Verification

- Run: `scripts/check.sh test` (runs the macOS `QuipuTests` suite)
- Run: `scripts/check.sh mobile` (builds `QuipuMobile`)
