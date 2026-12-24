# Dictation spike

Quipu evaluated a global dictation loop after the meeting-recorder roadmap: a system-wide shortcut, speech-to-text, and paste into the frontmost app through Accessibility.

## What the spike checked

- A global hotkey can be registered on macOS.
- Paste into another app requires Accessibility permission.
- Transcription can reuse Whisper or ElevenLabs, but the capture path is a single microphone, not Quipu's dual-track meeting recorder.

## Decision

Dictation stays out of the product. Quipu remains a native meeting recorder and local work archive. A paste-anywhere dictation tool would need always-on Accessibility access and a different UI, and it would not use the dual-track, project, or report workflow that defines Quipu.

The spike code lives in `Quipu/Services/DictationSpike.swift` and is not exposed in the interface.
