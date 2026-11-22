# Open-source release readiness

Review date: October 20, 2026. The initial preparation was committed and pushed as `608ce18`; this document also tracks the subsequent English-first update. The review includes the mobile companion, live transcription, custom CLI integration, and localization. It is not a certification that the application is defect-free.

## Verified results

| Check | Result |
| --- | --- |
| Mac unit tests after the English-first update | 64 test methods, 73 executions including parameterized cases: all passed. |
| Unsigned Mac Release build | Passed again for the English-first update. |
| Unsigned iOS Simulator Release build | Passed again for the English-first update. |
| Gitleaks 8.30.1, local history including the preparation commit | 47 commits scanned; no unresolved findings after retaining the ten reviewed historical false-positive fingerprints. |
| Gitleaks 8.30.1, updated public source snapshot including new files | No findings; ignored local artifacts were excluded. |
| Real Whisper smoke test | A synthetic Spanish phrase was converted to mono 16 kHz WAV and transcribed with `whisper-cli` and local `ggml-small.bin`, producing valid JSON. |
| Configuration | Project plist, shared scheme XML, script syntax, YAML, and local Markdown links checked. |
| Whitespace | Working-tree and staged diffs checked with `git diff --check`. |

Environment: Xcode 27.0, macOS 27.0.1, arm64 Mac. Mac tests used the Xcode test runner outside the assistant sandbox. Unsigned builds do not verify provisioning or distribution. Xcode emitted an App Intents metadata-extraction warning because the application does not depend on that framework; it did not prevent the builds.

The real Whisper check used speech synthesized by macOS, with no personal recordings or network calls. It recognized the phrase but wrote “Kipu” for “Quipu,” illustrating why proper names and results need review. This CLI check does not validate recording capture or app navigation.

The ten Gitleaks false positives were hashes in historical versions of `graphify-out/cache/stat-index.json`. Each detected value was compared against the JSON's cached hashes. `.gitleaksignore` records only exact fingerprints, not path-wide exclusions. A supplemental pattern scan checked 644 historical blobs. These scans do not guarantee detection of every secret type or cover remote references unavailable locally.

## Preparation fixes

- **Session loading:** metadata UUIDs must match their session directory. Duplicate metadata copied under a different directory no longer creates duplicate dictionary keys during loading.
- **Audio paths:** filenames escaping the session directory and symbolic links are rejected. Original files remain on disk; invalid sessions are omitted during loading.
- **iCloud import:** a staged copy is validated before committing the destination folder. An unreadable existing destination preserves the inbox copy instead of being mistaken for a completed import. A rejected delivery can be corrected and retried.
- **Duplicate report IDs:** comparing cached report records no longer uses an initializer that traps on repeated keys.
- **Contributor builds:** the mobile scheme is shared and unsigned check commands are available.
- **Repository:** Apache 2.0, NOTICE, third-party references, contribution/conduct/privacy/security documentation, templates, and CI are included. Generated graphs, local skills, and Xcode user settings were untracked while retaining their files on disk. History was not rewritten and still contains older copies.

Three regression tests were added for malformed sessions, rejected/retried imports, and source preservation when a destination is unreadable. Existing tests cover persistence, migrations, recovery, synthetic audio, generation, cancellation, localization, and live transcription with doubles.

## English-first update

- All published Markdown documents and GitHub contribution forms use English.
- English is the default interface and unsupported-system fallback on Mac and mobile. Explicit saved choices remain respected.
- The String Catalog source language, project development region, and native permission descriptions use English.
- New built-in templates, project context sections, report headings, speaker labels, and prompts use English. Custom templates may request another output language; stored user content remains unchanged.
- Whisper now receives the recording's selected recognition language, including automatic detection, instead of always receiving Spanish. New recording options default to English.
- New regression coverage checks fresh/invalid language preferences, explicit Spanish/system preferences, all three Whisper language choices through an executable stub, English/legacy speaker alignment, and preservation of custom content.

## Remaining checks before announcing the first release

These checks need an interactive session and, in some cases, real devices or provider accounts. Compilation alone does not establish that they pass.

- [ ] Make a short recording of your own microphone and system audio. Check permissions, individual mute controls, playback, and recovery after interrupting a recording.
- [ ] Transcribe that recording with the installed Whisper model; review timestamps, source selection, and recognition quality.
- [ ] Test each analysis provider advertised as validated, including authentication failures, cancellation, and preservation of earlier results.
- [ ] If advertising ElevenLabs support, test batch/live transcription with a real account, reconnection, and fallback after a network interruption. Current unit tests do not verify the live remote service contract.
- [ ] If advertising iCloud transfer, test signed iPhone-to-Mac delivery, screen locking, interrupted connections, and repeated delivery. Simulator compilation and local inbox tests do not exercise Apple's synchronization service.
- [ ] Confirm the GitHub workflow results after pushing the update. The `xcode-27` runner image is preview and availability may vary.
- [ ] Enable private vulnerability reporting when available for the public repository and verify the SECURITY link. See [GitHub's instructions](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/configure-vulnerability-reporting/configure-for-a-repository).
- [ ] Review the complete release diff, including earlier feature work, before announcing it. The initial snapshot is already committed and pushed.
- [ ] Decide whether the first release distributes source only or also a binary. Binary distribution needs signing, notarization, and installation verification on a clean Mac.
- [ ] Confirm public visibility only after review. Repository visibility has not been changed by this preparation.

## Follow-up improvements

1. Expand the `QuipuUI` smoke tests beyond stubbed transcription and the interrupted-recording case; the separate scheme uses isolated session and project storage.
2. Gradually separate recording, library, and report coordination from `AppModel` while retaining behavioral tests.
3. Surface Keychain write failures in the UI; the current adapter does not return `SecItemAdd`/`SecItemUpdate` failure codes to callers.
4. Strengthen recovery across multiple session-file writes: each write is atomic, but the whole session is not a transaction.
5. Validate installation/onboarding in a fork without preinstalled tools and add public screenshots using synthetic data.

These are follow-up consolidation work rather than a broad restructuring bundled into release preparation.
