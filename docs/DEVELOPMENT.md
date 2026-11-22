# Development

## Environment and layout

- Xcode 27; macOS 26.6 or later to run the current Mac target.
- iOS/iPadOS 26.0 or later for the mobile companion.
- The project currently has no third-party Swift Package Manager dependencies. Whisper, analysis CLIs, and pyannote are configured outside the build.

```text
Quipu/          # Mac SwiftUI app, AppModel, and macOS-specific services
QuipuMobile/    # iOS microphone recorder and iCloud delivery
Shared/         # models, persistence, microphone capture, and translations
QuipuTests/     # Swift Testing unit and service tests
QuipuUITests/   # initial UI test target, outside the shared test scheme
scripts/        # reproducible checks
```

`AppModel` coordinates recording, processing, and reports. Services are injected through protocols in `Shared/Services/ServiceProtocols.swift`. `MeetingProcessingPipeline` prepares/transcribes audio, aligns source timestamps, removes echo when requested, and applies optional diarization. `LocalMeetingRepository` is an actor that serializes session storage and supports older metadata formats.

Files are written atomically one at a time; the session as a whole is not a disk transaction. Back up important sessions before testing migrations.

## Build and test

```sh
scripts/check.sh
scripts/check.sh ui
scripts/check.sh mobile
scripts/check.sh release
```

The default command runs `QuipuTests` on Mac; `mobile` builds Release for a generic iOS Simulator and `release` builds the Mac Release configuration. Signing is disabled and DerivedData is temporary, so these checks do not require certificates. An unsigned build does not verify iCloud or recording permissions.

To run the app, use Xcode with your development signing and grant microphone/system audio access. Automated tests do not cover a real meeting or paid-provider requests. The separate `QuipuUI` scheme tests recording setup, settings navigation, simulated capture, processing of synthetic audio with a stub transcription service, recovery of an interrupted recording, and a targeted accessibility-description audit. It uses isolated session, project and app preference stores and requires an interactive macOS desktop. The scope and unresolved full-audit findings are documented in [Accessibility review](ACCESSIBILITY_REVIEW.md).

## Signing and iCloud in a fork

The project retains its existing identifiers to preserve stored data and Keychain access for existing installations. Team and bundle IDs are not credentials, but a fork cannot assume access to another team's container.

1. Select your development team in **Signing & Capabilities** for the targets you run.
2. Use bundle identifiers you can register.
3. For iCloud, register your own container and update its identifier in both Mac/iOS entitlements and `ICloudInbox.containerIdentifier`.
4. Use the same iCloud account on both devices and enable iCloud Drive.

Never commit provisioning profiles, certificates, or private keys. An unsigned simulator build verifies code; synchronization needs properly signed apps, capabilities, and devices.

## English-first localization

English is the default interface language on both platforms and the fallback for unsupported system languages. Explicit English, Spanish, or system-language preferences remain respected. `AppLanguage.resolve(preference:)` centralizes that behavior; use `AppLanguage.defaultLanguage` for `@AppStorage` defaults.

The shared `Shared/Resources/Localizable.xcstrings` catalog has English as its source language and explicit English/Spanish values. Existing Spanish keys remain stable lookup identifiers, not the default display language. Use `AppLanguage.bundle` and its locale when resolving strings. Test translations, plural forms, and format arguments in both languages.

New recording options default to English speech recognition. Both Whisper and ElevenLabs receive the recording's selected language; automatic mode requests detection. Speech recognition is independent of interface language. Report prompts and built-in content default to English; a template can explicitly request another output language.

Do not translate saved user content during a language change. New transcripts use `You` and `Speaker N`; `TranscriptSpeaker` also recognizes legacy `Tú`/`Hablante N` labels for alignment, echo cleanup, and diarization. Preserve that compatibility when adding providers.

Use only synthetic transcript fixtures and your own test audio. Do not attach private meetings to the repository.

## Optional code graph

`AGENTS.md` describes graphify navigation when a local graph exists. It is not a build dependency. After code changes in a checkout using it, run `graphify update .`. Generated output and local skill installations are excluded from the public source tree.

## Continuous integration

The build workflow uses the `xcode-27` image, currently documented by GitHub as preview: [official announcement](https://github.com/actions/runner-images/issues/14404). It runs Mac tests and unsigned Mac/iOS Release builds without provider secrets. Local success does not establish the result of the GitHub workflow.

The secret-scan job runs a pinned Gitleaks version with a verified archive checksum over the full checkout history. `.gitleaksignore` lists only exact fingerprints of reviewed historical false positives: graphify cache hashes. Entire paths are not excluded. To scan locally with Gitleaks installed:

```sh
gitleaks git --redact --log-opts=--all .
```

Signed, notarized DMGs are published by a separate workflow when a version tag is pushed. See [RELEASING.md](RELEASING.md).

This command does not cover uncommitted changes; review them too before publishing. Removing a file from the current tree does not remove it from history.

Evidence, limitations, and remaining manual checks are recorded in [RELEASE_READINESS.md](RELEASE_READINESS.md).
