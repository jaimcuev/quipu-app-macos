# Adding a provider

Quipu currently compiles provider adapters into the application. It does not load third-party plugins at runtime.

## Transcription

1. Add a stable `TranscriptionProvider` ID and a description in `Shared/Models/RecordingOptions.swift`. A batch or live model name may be absent; the names drive the available modes and privacy notice. Do not reuse an existing ID.
2. Implement `TranscriptionService`, `LiveTranscriptionService`, or both. Batch and live have separate contracts because a service may offer only one mode. Preserve cancellation and do not send audio unless that mode is selected.
3. Register factories, separate readiness checks and, if needed, a `ProviderCredential` in `ProviderCatalog`. The unavailable fallback preserves unknown session IDs and does not select another provider.
4. Add configuration UI and diagnostic probes appropriate to the provider. `CredentialField` can be reused for Keychain-backed secrets; provide clear setup and data-destination information. Credentials are not saved in a session or in CLI arguments.
5. Extend contract tests for registry uniqueness, mode support, readiness, errors, cancellation, and stored-result provenance. Use transport fakes for request and response cases; run real-account checks separately before claiming a remote integration is verified.

## Analysis

Define a stable `MeetingAnalysisProvider` ID and description, implement `MeetingAnalysisService`, and register its factory and readiness check in `ProviderCatalog`. CLI adapters may also provide diagnostics metadata for the settings and recording setup screens. If the service needs credentials, declare a `ProviderCredential` and configure its UI without storing secrets in report data.

`ProviderFailure` provides common categories for known batch and analysis failures while retaining the provider's message. Cancellation remains cancellation. Live session state and error events still follow `LiveTranscriptionService` and may carry provider-specific details; do not assume that all remote errors or retry decisions are normalized.

## Compatibility and verification

Provider IDs are persisted as strings. An older version retains an unknown transcription ID when loading and saving a session, but cannot process it without a matching adapter. Analysis defaults with unknown IDs fall back to the existing default; generated reports retain their recorded engine text. Do not rename a provider ID without a migration.

Run `scripts/check.sh test`, `scripts/check.sh ui` on an interactive Mac, and `scripts/check.sh mobile` when shared models change. The UI tests use simulated capture and transcription; they do not validate a remote provider, a real microphone, billing, authentication, or live reconnection. `docs/RELEASE_READINESS.md` lists checks requiring real devices and accounts.
