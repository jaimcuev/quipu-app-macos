# Herramientas, modelos y servicios externos

La licencia Apache 2.0 de Quipu cubre el código y la documentación propios del proyecto. Las herramientas, modelos y servicios externos conservan sus licencias y condiciones. Este repositorio no incluye sus binarios ni pesos de modelos.

| Componente | Integración | Referencia |
| --- | --- | --- |
| Swift, SwiftUI, AVFoundation, ScreenCaptureKit e iCloud | Compilación y frameworks de Apple | [Apple Developer](https://developer.apple.com/support/terms/) |
| whisper.cpp | Ejecutable externo instalado por el usuario | [Código y licencia MIT](https://github.com/ggml-org/whisper.cpp/blob/master/LICENSE) |
| Modelos Whisper convertidos a GGML | Descarga independiente | [Repositorio de modelos](https://huggingface.co/ggerganov/whisper.cpp) |
| pyannote.audio | Entorno Python opcional instalado por el usuario | [Código y licencia](https://github.com/pyannote/pyannote-audio) |
| pyannote/speaker-diarization-3.1 | Descarga opcional, sujeta a las condiciones de acceso del modelo | [Ficha del modelo](https://huggingface.co/pyannote/speaker-diarization-3.1) |
| ElevenLabs | API de transcripción opcional | [Términos](https://elevenlabs.io/terms-of-use) |
| Codex, Claude e IBM Bob | CLIs opcionales instalados y autenticados por el usuario | [Codex](https://github.com/openai/codex), [Claude](https://code.claude.com/docs/en/overview), [IBM Bob](https://www.ibm.com/products/bob) |
| CLI personalizado | Ejecutable elegido por el usuario | Licencia y términos del ejecutable elegido |

Si distribuyes una versión que incorpora herramientas, dependencias Python o modelos dentro del bundle, revisa las versiones exactas, conserva sus licencias y avisos y cumple sus condiciones de redistribución. La posibilidad de descargar un modelo no implica que sus términos sean los mismos que los del motor que lo ejecuta.

Las herramientas locales de agentes y los artefactos generados de graphify no forman parte del código de la aplicación y no son necesarios para compilarla. No se relicencian bajo Apache 2.0 por aparecer en el historial de desarrollo.
