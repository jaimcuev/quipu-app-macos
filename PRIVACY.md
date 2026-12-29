# Privacy and data

Quipu has no first-party telemetry or analytics. Where data goes depends on the features you enable.

| Feature | Data and destination |
| --- | --- |
| Mac recording and audio import | Audio and metadata in Application Support on your Mac. |
| Local Whisper | Audio processed by `whisper.cpp` on your machine. Model downloads contact Hugging Face. |
| Apple Speech | Audio processed on your Mac by the system speech model. The first use of a language may download that model from Apple. |
| Local diarization | Audio processed by pyannote on your machine. Installation and model downloads contact their repositories; model access may require a token and acceptance of conditions. |
| ElevenLabs final transcription | Selected audio tracks sent to ElevenLabs. |
| ElevenLabs live transcription | Audio detected as speech sent to ElevenLabs during recording. Detection may also include noise or echo. |
| Reports, live questions, and project context | Transcripts, personal notes, saved questions, dictionary terms, and context included in the prompt passed to the selected CLI. Codex, Claude, and Bob may send them to their providers using your account. A custom CLI determines its own destination. |
| Local MCP server | If you enable it, a client on this Mac can read sessions, transcripts, reports, notes, questions, and project context. Audio, API keys, and paths outside Application Support are not exposed. |
| iPhone/iPad app | Recordings sent to the configured iCloud container for delivery to the Mac. The Mac removes the inbox copy after import; the phone retains its local copy until you delete it. |
| Export, copy, or print | Files or text sent to your selected destination. |

## Retention

Mac sessions are stored in `~/Library/Application Support/Quipu/Sessions/`, including audio, transcripts, reports, and metadata. Projects and templates are also stored locally. Temporary files may exist during processing; the app attempts to clean them up afterward and on launch after an interruption.

Turning off **Keep audio after processing** removes a session's original tracks after successful processing. It does not delete transcripts, reports, notes, saved questions, exports, or copies made by other apps. Deleting a Mac session does not delete its iPhone copy. Questions asked during or after a meeting are saved with that session.

Quipu does not offer secure erasure or control backups held by macOS, iCloud, or external services. Local data has no additional Quipu encryption; use device protections appropriate to its sensitivity.

## External services

Costs, limits, retention, and data usage depend on your account and each provider's terms. Local transcription does not make a remote analysis provider's reports local. Check your provider before processing sensitive content and avoid storing secrets in custom CLI arguments.

Inform participants and obtain the necessary consent before recording. Review AI results before relying on them: transcripts, speaker labels, and generated decisions can be inaccurate.
