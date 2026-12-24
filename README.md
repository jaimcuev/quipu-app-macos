# Quipu

A native meeting recorder for Mac with local transcription, optional live captions, and reusable AI reports. A companion iPhone and iPad app records in-person meetings and sends them to your Mac through iCloud.

**Status:** active development, currently distributed as source code. English is the default language; Spanish is also available. You bring your own models, CLI tools, and provider accounts.

[Contributing](CONTRIBUTING.md) · [Development](docs/DEVELOPMENT.md) · [Privacy](PRIVACY.md) · [Security](SECURITY.md) · [Code of conduct](CODE_OF_CONDUCT.md)

## What you can do

| Area | Current capabilities |
| --- | --- |
| Record | Capture microphone and system audio as separate tracks, use the menu bar controls, mute either source, monitor levels, and receive silence or write-failure warnings. |
| Transcribe | Run `whisper.cpp` locally or use ElevenLabs Scribe v3 for recorded audio. Choose from the supported recognition languages, or detect automatically. A local dictionary seeded from people and projects can bias Whisper and ElevenLabs, and is included when generating reports or answering questions. |
| Follow meetings live | Stream speech to ElevenLabs Scribe v3 Live, diarize the system track, search the transcript so far, and keep questions with the meeting. |
| Choose per meeting | Override the final provider, recognition language, live provider, and finalization behavior for one recording without changing your defaults. |
| Refine transcripts | Edit individual segments with undo/redo, search, filter by speaker, rename speakers, and optionally identify separate voices with local pyannote. |
| Generate reports | Use Codex, Claude, IBM Bob, or a custom CLI. Define templates with their own text/list sections, generate up to three reports concurrently, and keep previous report versions. |
| Organize work | Group meetings into projects and optional organizations. Maintain a living project context, manage people and reporting relationships, and optionally share an organization's directory through iCloud. |
| Import and combine | Import existing audio or merge two recordings into a new session while keeping the originals. |
| Export | Save reports as Markdown, transcripts as text, and subtitles as SRT; copy content or print/save reports as PDF. |
| Record on iPhone/iPad | Record the microphone, including with the screen locked, and transfer completed recordings to your Mac through an iCloud inbox. |

## Requirements

- **Mac:** macOS 26.6 or later; Xcode 27 to build this checkout.
- **iPhone/iPad companion:** iOS/iPadOS 26 or later; valid signing and an iCloud container for device-to-Mac transfer.
- Microphone permission, plus **System Settings → Privacy & Security → Screen & System Audio Recording** for system audio on Mac. Quipu records audio only.
- **Local transcription:** `whisper.cpp` and a multilingual GGML model. Alternatively, configure an ElevenLabs API key for cloud transcription.
- **Reports and live questions:** an installed, authenticated Codex, Claude, or IBM Bob CLI, or an executable implementing the custom CLI contract. Recording and transcription do not require reports.

## Build and start

1. Clone the repository and open `Quipu.xcodeproj` in Xcode.
2. Select the shared **Quipu** scheme and **My Mac**.
3. Configure your development team as needed, then run with `⌘R`.
4. Grant microphone and system audio permissions. Restart Quipu if macOS requests it after granting screen recording access.
5. Open **Settings → Transcription** to configure a provider and **Settings → Generative AI** to configure reports.

For unsigned builds, tests, and signing/iCloud setup in a fork, see [Development](docs/DEVELOPMENT.md). A fork needs its own registered iCloud container; the checked-in container is not a shared public service.

### Make your first recording

1. Choose **New recording**, enter a title and participants, and confirm that participants have been informed.
2. Review the provider, recognition language, and optional live transcription choices for this meeting.
3. Record, using the individual microphone/system mute controls when needed.
4. Stop. Without live transcription, the recording stays ready for you to process manually.
5. Process the audio, choosing both tracks with echo cleanup, both unfiltered, microphone only, or system audio only.
6. Open **Reports** and choose one or more templates and an analysis provider. Use the **Transcript** and **Audio** tabs to review the sources.

You can also import an audio file from the main window or menu bar. Quipu copies the original into a session and runs the same processing pipeline.

## Transcription

### Local Whisper

The default locations are `/opt/homebrew/bin/whisper-cli` and `~/Library/Application Support/Quipu/Models/ggml-small.bin`. You can configure other paths in Settings; runtime diagnostics check the executable and model.

```sh
brew install whisper-cpp
mkdir -p "$HOME/Library/Application Support/Quipu/Models"
curl -fL 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin' \
  -o "$HOME/Library/Application Support/Quipu/Models/ggml-small.bin"
```

Whisper runs locally and uses the recognition language saved with the recording. New installations default to English; select Spanish or automatic detection for other recordings. New microphone segments are labeled **You**, and system/imported audio starts as **Speaker 1**. Processing also recognizes the Spanish speaker labels stored by older builds.

Quipu filters common non-speech annotations and can reprocess sessions whose audio is still available. A mixed recording does not identify individual people by itself. When the dictionary has terms, Whisper receives them as an initial prompt so names and uncommon words are more likely to keep their spelling.

### ElevenLabs: recorded audio and live transcription

In **Settings → Transcription**, choose the final provider and the optional live provider separately:

- **Final transcription:** local Whisper or ElevenLabs Scribe v3.
- **Live transcription:** off by default, or ElevenLabs Scribe v3 Live with a separate stream for each source.
- **When stopping:** use the completed live transcript as final, or transcribe the saved audio again with the final provider. Incomplete live results fall back to the final provider.

Live streaming uses voice gating to reduce silence sent to the service, with short buffers around detected speech and microphone echo suppression. The live panel shows sent-audio usage. Voice detection can still include noise and echo; it is not a billing guarantee.

While recording, search what has been said and ask questions using your selected analysis provider and any available project context. Questions stay with the meeting after you stop, and you can ask again from the saved transcript or across a project's original transcripts. The audio remains saved locally during recording; the live connection attempts to reconnect after interruptions.

Personal notes can be written during or after the meeting and are included in report prompts as untrusted data. Dictionary terms are also included in report and question prompts so the analysis provider can keep uncommon names and words. A built-in follow-up template drafts a recap; it does not send anything on its own.

An optional local MCP server (`Quipu --mcp`) can expose sessions, transcripts, reports, notes, questions, and project context to a client on this Mac. It is read-only and does not return audio or API keys.

The API key is stored in Keychain. Development launches may also use `ELEVENLABS_API_KEY` from the environment. Cloud transcription sends audio to ElevenLabs and uses your account's quota and terms.

### Optional speaker identification

Local pyannote can split system/imported audio into **Speaker 1**, **Speaker 2**, and so on. Settings includes setup instructions for a Python environment under `~/Library/Application Support/Quipu/pyannote-venv` and the `pyannote/speaker-diarization-3.1` model. Model access may require accepting its conditions and providing a Hugging Face token in Keychain.

If diarization is unavailable or fails, Quipu retains the transcript and displays the reason. Speaker identification is local after model setup; it is not biometric recognition across meetings.

## Reports, templates, and project context

Choose a default provider in **Settings → Generative AI**, or override it when generating a report. The built-in general template covers summary, topics, decisions, tasks, commitments, risks, and next steps. Custom templates define their own text/list sections and instructions.

Generate multiple templates from one transcript without transcribing again. Each report records its actual engine and template snapshot. Regenerating a report preserves its previous version; the report view groups versions by template. Provider failures leave existing transcripts and reports available for retry.

Projects can include a client name and configurable context sections. A project's living context synthesizes its transcribed meetings, records its source sessions, and keeps previous context versions. You can refresh it manually; processing a new meeting refreshes an existing project context. It is generated from original transcripts rather than repeatedly summarizing earlier summaries.

Organizations group projects and provide a directory of people with roles, email addresses, LinkedIn links, custom fields, and reporting relationships. Participants can be linked to profiles from a meeting. An organization can optionally be shared through iCloud; its directory, project names, profile fields, and relationships are shared, while recordings, transcripts, reports, project context, and links to local meetings remain on the device. Collaboration requires an iCloud account and is currently experimental: two-account sharing, revocation, offline recovery, and conflict handling still need end-to-end verification. See [Cloud sharing](Quipu/Services/CLOUD_SHARING.md) for setup and current limitations.

New built-in templates, report headings, project context sections, and report prompts use English. A custom template can explicitly request another output language. Existing user-authored templates, transcripts, reports, and project names are preserved.

### Supported analysis providers

| Provider | Setup and behavior |
| --- | --- |
| Codex CLI | Install and run `codex login`. Quipu checks `codex login status` and uses a noninteractive, ephemeral run with a read-only sandbox and schema-validated JSON. |
| Claude CLI | Install and run `claude auth login`. Quipu checks authentication and requests structured output without tools or session persistence. |
| IBM Bob CLI | Configure its executable and API key in Settings, or provide `BOB_API_KEY` for development. Runs noninteractively with JSON output. |
| Custom CLI | Configure an executable path and one argument per line. Receives the prompt on stdin and must return only a JSON object matching the supplied section schema on stdout. Send diagnostics to stderr. Arguments are passed directly without shell expansion. |

Custom CLI configuration is used for reports, live questions, and project context. Settings verifies that the executable exists; a real generation verifies the adapter's response. Use a trusted executable and keep secrets out of its stored arguments.

## iPhone and iPad companion

Select the shared **QuipuMobile** scheme. The companion records microphone audio only; iOS does not let it capture other apps' audio. Transcription and reports happen on Mac.

1. Record and stop on the mobile device, including while the screen is locked.
2. The recording is placed in the configured iCloud container's `Inbox`.
3. The Mac downloads and imports it as a session ready to process, then removes the inbox copy after a successful import.
4. The mobile app shows pending, uploading, waiting-for-Mac, and delivered states. Its local recording stays until you delete it.

Both apps need compatible signing, the same configured container, the same iCloud account, and iCloud Drive enabled. Only mobile recordings use this transfer path; Mac recordings are not uploaded to the inbox. See [fork setup](docs/DEVELOPMENT.md#signing-and-icloud-in-a-fork).

## Storage and recovery

```text
~/Library/Application Support/Quipu/
├── Models/                     # downloaded Whisper models
├── pyannote-venv/              # optional local diarization environment
└── Sessions/<UUID>/
    ├── metadata.json           # session metadata and report records
    ├── microphone.m4a
    ├── system-audio.m4a
    ├── transcript.json
    ├── transcript.txt
    ├── live-transcript.json    # when live transcription is used
    ├── report.md               # latest generated report
    └── reports/<UUID>.md       # individual reports
```

Audio is recorded as fragmented AAC/M4A so interrupted recordings can usually be recovered on the next launch, with the last few seconds potentially missing. Earlier CAF recordings remain supported. Projects, context history, and custom templates are stored locally as well.

**Settings → Transcription → Recording and storage** controls whether original audio is kept after successful processing. Deleting audio does not remove transcripts, reports, exports, backups, or the iPhone's copy. See [Privacy](PRIVACY.md) for data destinations and retention limits.

## Language

English is the default interface language on Mac and mobile. **Settings → Language** on Mac and the globe menu on mobile let you select English, Spanish, or the system language. Unsupported system languages fall back to English. Explicit saved language choices remain in effect, independently on each device.

Interface language, speech recognition language, and report output language are separate choices. Switching the interface does not translate saved content or change a recording's recognition options. The shared String Catalog includes English and Spanish translations, plural forms, and interpolation checks.

## Development and checks

```sh
scripts/check.sh          # Mac unit tests
scripts/check.sh ui       # Mac interface smoke test (interactive desktop required)
scripts/check.sh release  # unsigned Mac Release build
scripts/check.sh mobile   # unsigned iOS Simulator Release build
```

The code is organized into `Quipu/` (Mac app and services), `QuipuMobile/` (mobile recorder), and `Shared/` (models, storage, capture, and localization). Services use protocols and dependency injection. CI runs unit tests, both release builds, and a full-history Gitleaks scan; the UI smoke test runs separately on an interactive Mac. See [Development](docs/DEVELOPMENT.md), [provider integration](docs/PROVIDER_INTEGRATION.md), [performance baseline](docs/PERFORMANCE_BASELINE.md), and the [release readiness review](docs/RELEASE_READINESS.md) for test scope and remaining device/provider checks.

## Privacy and current limits

- Quipu has no first-party telemetry. Local Whisper and local diarization process audio on your machine; cloud transcription and analysis providers receive the data needed for the features you enable.
- App Sandbox is disabled on Mac because Quipu launches external executables. Install trusted tools. Unsigned builds do not validate signing, notarization, or iCloud provisioning.
- There is no automatic meeting-app detection, calendar integration, or cross-meeting biometric voice identification. Speaker activity attribution has no live meeting-app event source yet.
- Transcription and generated reports can be wrong. Review them and obtain participants' consent before recording.

## Contributing and license

Issues and pull requests are welcome in English or Spanish; repository documentation is maintained in English. Read [CONTRIBUTING.md](CONTRIBUTING.md) and use synthetic examples rather than private meeting data.

Quipu is licensed under [Apache License 2.0](LICENSE). See [NOTICE](NOTICE) and [THIRD_PARTY.md](THIRD_PARTY.md) for attribution and external components. Provider accounts, credits, models, and third-party content have their own terms.

---

<!-- EGM Repository Blueprint (Hay). Developer-facing contract index; the sections above are the user guide. -->

## System Overview

Quipu is an Xcode project (`Quipu.xcodeproj`) with two app targets. The macOS `Quipu` target records microphone and system audio, transcribes and diarizes it, and generates reports through external CLIs. The iOS `QuipuMobile` target records microphone audio only and hands finished sessions to the Mac through an iCloud Drive inbox. Both targets compile `Shared/`, which owns the domain model, the service protocols, on-disk session storage, microphone capture, and the iCloud inbox. Mac-only service implementations live in `Quipu/Services` and are orchestrated by a single `AppModel` (`Quipu/ViewModels/AppModel.swift`).

## Subdirectories & System Boundaries

- Quipu: [./Quipu/README.md](./Quipu/README.md) - macOS app target: `QuipuApp` (@main), `ContentView`, and child packages [Services](./Quipu/Services/README.md) (capture, transcription, diarization, analysis CLIs, pipeline, export, Keychain, diagnostics), [ViewModels](./Quipu/ViewModels/README.md) (`AppModel` orchestrator), and [Views](./Quipu/Views/README.md) (SwiftUI screens).
- QuipuMobile: [./QuipuMobile/README.md](./QuipuMobile/README.md) - iOS recorder: `MobileModel` records with `MicrophoneCaptureService` and syncs `readyToProcess` sessions to the iCloud inbox.
- Shared: [./Shared/README.md](./Shared/README.md) - code compiled into both targets: [Models](./Shared/Models/README.md) (`MeetingSession`, `ReportTemplate`, `MeetingProject`, `RecordingOptions`, `AppLanguage`, project stores) and [Services](./Shared/Services/README.md) (`ServiceProtocols.swift`, `LocalMeetingRepository`, `MicrophoneCaptureService`, `FragmentedAudioWriter`, `ICloudInbox`). `Shared/Resources` holds only `Localizable.xcstrings`.
- scripts: [./scripts/README.md](./scripts/README.md) - `check.sh [test|release|mobile]` wraps `xcodebuild` with a temporary DerivedData directory.
- QuipuTests / QuipuUITests: test targets (no contract).
- docs: [DEVELOPMENT.md](docs/DEVELOPMENT.md) and [RELEASE_READINESS.md](docs/RELEASE_READINESS.md) (no contract).

## Global Invariants

- Services are consumed through the protocols in `Shared/Services/ServiceProtocols.swift` (`AudioCaptureService`, `TranscriptionService`, `SpeakerDiarizationService`, `MeetingAnalysisService`, `MeetingRepository`); `AppModel.init` accepts injected implementations for tests.
- Session folders are owned by `LocalMeetingRepository`: `loadSession(in:expectedID:)` requires the ID to match the folder name, and `adopt(folder:)` never overwrites an existing session.
- An iCloud inbox recording is removed only after `LocalMeetingRepository.adopt` succeeds or returns `nil` because the session already exists on the Mac (`Quipu/Services/ICloudInboxImporter.swift:importReady`). `QuipuMobile` uploads only `readyToProcess` sessions and never the one being recorded (`MobileModel.sync()`).
- Every external CLI runs through `runCancellable` with a timeout (`Quipu/Services/ProcessExecution.swift`). Transcripts are untrusted prompt input, and `ReportPromptKit.safetyPreamble` is sent with every analysis prompt.
- `Shared/` must compile for both macOS and iOS; platform-specific code is guarded with `#if os(...)`.
- `Quipu/`, `Shared/`, and `QuipuMobile/` are Xcode folder-synchronized groups, so every file in them becomes a target member. Contract `README.md` files are excluded through `PBXFileSystemSynchronizedBuildFileExceptionSet` entries in `Quipu.xcodeproj/project.pbxproj`; add any new one there, or duplicate `README.md` resources break the build.
- Persisted data from older versions stays readable: `ReportTemplate.init(from:)` and `MeetingReport.init(from:)` decode the legacy formats, and `MeetingSession.reportRecords` falls back to the legacy `report` field.

## Global Side Effects

- Local disk: `~/Library/Application Support/Quipu/` (`Sessions/<uuid>/`, `projects.json`, `project-contexts.json`, `pyannote-venv/diarize.py`).
- iCloud Drive ubiquity container `iCloud.com.morph.Quipu/Inbox` (`Shared/Services/ICloudInbox.swift`).
- Network: ElevenLabs HTTPS `api.elevenlabs.io/v1/speech-to-text` and WebSocket `wss://api.elevenlabs.io/v1/speech-to-text/realtime`.
- Child processes: `whisper-cli`, `codex`, `claude`, `bob`, the custom CLI, and pyannote `python3`.
- Keychain (`KeychainService`: ElevenLabs, Bob, Hugging Face keys), UserDefaults (preferences, `reportTemplates`, `interfaceLanguage`), ScreenCaptureKit and microphone permissions, and `os.Logger` subsystem `com.morph.Quipu`.

## System Verification

- Run: `scripts/check.sh test` (macOS unit tests, `QuipuTests`)
- Run: `scripts/check.sh ui` (isolated macOS interface smoke test, `QuipuUITests`)
- Run: `scripts/check.sh release` (unsigned macOS Release build)
- Run: `scripts/check.sh mobile` (unsigned `QuipuMobile` iOS Simulator build)
