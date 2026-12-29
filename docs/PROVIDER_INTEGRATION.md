# Adding a provider

Quipu currently compiles provider adapters into the application. It does not load third-party plugins at runtime.

## Transcription

1. Add a stable `TranscriptionProvider` ID and a description in `Shared/Models/RecordingOptions.swift`. A batch or live model name may be absent; the names drive the available modes and privacy notice. Do not reuse an existing ID. Local engines set `isCloud` to false so the interface does not claim that audio leaves the Mac.
2. Implement `TranscriptionService`, `LiveTranscriptionService`, or both. Batch and live have separate contracts because a service may offer only one mode. Preserve cancellation and do not send audio unless that mode is selected.
3. Register factories, separate readiness checks and, if needed, a `ProviderCredential` and localized credential presentation in `ProviderCatalog`. The unavailable fallback preserves unknown session IDs and does not select another provider.
4. Supply any provider-specific settings and diagnostics in the adapter registration. Standard Keychain credential fields are rendered from credential metadata; credentials are not saved in a session or in CLI arguments. More specialized configuration still requires a dedicated settings view.
5. Extend contract tests for registry uniqueness, mode support, readiness, errors, cancellation, and stored-result provenance. Use transport fakes for request and response cases; run real-account checks separately before claiming a remote integration is verified.

## Analysis

Define a stable `MeetingAnalysisProvider` ID and description, implement `MeetingAnalysisService`, and register its factory in `ProviderCatalog`. CLI adapters declare an executable locator, probe arguments, response validator and display metadata in the registration; diagnostics and settings iterate the registered probes. If the service needs a standard Keychain credential, declare its `ProviderCredential` and presentation there too. Provider-specific transports and specialized setup remain separate implementations.

`ProviderFailure` provides common categories for known batch and analysis failures while retaining the provider's message. Cancellation remains cancellation. Live session state and error events still follow `LiveTranscriptionService` and may carry provider-specific details; do not assume that all remote errors or retry decisions are normalized.

## Compatibility and verification

Provider IDs are persisted as strings. An older version retains an unknown transcription ID when loading and saving a session, but cannot process it without a matching adapter. Analysis defaults with unknown IDs fall back to the existing default; generated reports retain their recorded engine text. Do not rename a provider ID without a migration.

Run `scripts/check.sh test`, `scripts/check.sh ui` on an interactive Mac, and `scripts/check.sh mobile` when shared models change. The UI tests use simulated capture and transcription; they do not validate a remote provider, a real microphone, billing, authentication, or live reconnection.
