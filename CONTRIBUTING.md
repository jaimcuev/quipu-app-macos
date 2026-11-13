# Contributing to Quipu

Issues and pull requests are welcome in English or Spanish. Repository documentation is maintained in English. Quipu is under active development: small, verifiable proposals are the best way to get started. Maintainers decide which changes to accept; response times are not guaranteed.

## Set up your environment

1. Clone your fork and open `Quipu.xcodeproj` with Xcode 27.
2. Select the shared **Quipu** scheme and **My Mac**. The current minimum is macOS 26.6.
3. For signed devices and iCloud, configure your development team and identifiers as described in [Development](docs/DEVELOPMENT.md).
4. Run `scripts/check.sh`. Unit tests use doubles and temporary files; no provider keys, downloaded models, or paid accounts are required.

For real transcription, install Whisper and a model as described in the [README](README.md). Reports require a separately configured analysis provider.

## Propose a change

- Search existing issues first. Discuss substantial architecture changes or new providers in an issue before implementing them.
- Use a descriptive branch name and keep each PR focused on one problem. `main` only changes through pull requests; run `git config core.hooksPath .githooks` once per clone to enable the `pre-push` hook that blocks direct pushes to it.
- Explain the previous behavior, the new behavior, and how you verified it. Include screenshots for UI changes, without real meeting data.
- Add regression coverage for logic, persistence, cancellation, and processing fixes. Documentation and small visual changes need verification appropriate to their scope.
- Update affected documentation and translations when public behavior changes.

## Conventions

- Use SwiftUI for presentation and services behind protocols with dependency injection for processing.
- Keep blocking disk, network, audio, and process work off the main actor. Respect cancellation and preserve original data on failure.
- Use `Process` with separate arguments, not shell interpolation. Do not enable agent tools to interpret transcripts.
- Preserve saved-file compatibility or include a tested migration.
- English is the default interface and documentation language. Keep Spanish available through `Shared/Resources/Localizable.xcstrings` and `AppLanguage`; verify both languages, plural rules, and interpolated values.
- Existing localization keys are stable lookup identifiers, including older Spanish keys. Both English source values and Spanish translations must be present; do not silently change stored user content when adjusting UI language.
- Do not commit recordings, private transcripts, tokens, provisioning profiles, downloaded models, or Xcode user state. Use synthetic fixtures.

## Security and conduct

Follow the [code of conduct](CODE_OF_CONDUCT.md). Report vulnerabilities through [SECURITY.md](SECURITY.md) rather than public issues.

## Contribution license

Unless explicitly agreed otherwise, contributions intentionally submitted for inclusion in Quipu are offered under Apache 2.0, like the project itself. You retain ownership of your contributions. Only submit code and assets you have the right to share, and identify applicable licenses and attribution.
