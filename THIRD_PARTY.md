# External tools, models, and services

Quipu's Apache 2.0 license applies to the project's own code and documentation. External tools, models, and services retain their licenses and terms. This repository does not bundle their binaries or model weights.

| Component | Integration | Reference |
| --- | --- | --- |
| Swift, SwiftUI, AVFoundation, ScreenCaptureKit, Speech, and iCloud | Apple build tools and frameworks | [Apple Developer](https://developer.apple.com/support/terms/) |
| whisper.cpp | User-installed external executable | [Source and MIT license](https://github.com/ggml-org/whisper.cpp/blob/master/LICENSE) |
| Whisper models converted to GGML | Independent download | [Model repository](https://huggingface.co/ggerganov/whisper.cpp) |
| pyannote.audio | Optional user-installed Python environment | [Source and license](https://github.com/pyannote/pyannote-audio) |
| pyannote/speaker-diarization-3.1 | Optional download subject to the model's access conditions | [Model card](https://huggingface.co/pyannote/speaker-diarization-3.1) |
| ElevenLabs | Optional transcription API | [Terms](https://elevenlabs.io/terms-of-use) |
| Codex, Claude, and IBM Bob | Optional user-installed and authenticated CLIs | [Codex](https://github.com/openai/codex), [Claude](https://code.claude.com/docs/en/overview), [IBM Bob](https://www.ibm.com/products/bob) |
| Custom CLI | User-selected executable | The chosen executable's license and terms |

If you distribute a build bundling tools, Python dependencies, or models, review the exact versions, preserve their licenses and notices, and comply with their redistribution conditions. Availability for download does not mean a model has the same license as the engine running it.

Local agent tools and generated graphify artifacts are not part of the application and are not needed to build it. Their presence in development history does not relicense them under Apache 2.0.
