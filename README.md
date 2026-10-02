# Quipu

Quipu es un MVP nativo para macOS que graba reuniones en dos fuentes separadas, conserva todo localmente y permite generar varios reportes desde una misma transcripción.

## Requisitos

- macOS 26 o posterior.
- Xcode 27 para compilar este checkout (el deployment target es macOS 26.6).
- Permiso de micrófono.
- Permiso de **Privacidad y seguridad → Grabación de pantalla y audio del sistema**.
- `whisper.cpp` y un modelo GGML multilingüe para la transcripción real.

## Ejecutar

1. Abre `Quipu.xcodeproj` en Xcode.
2. Selecciona el scheme **Quipu** y el destino **My Mac**.
3. Pulsa **Run** (`⌘R`).
4. Acepta las solicitudes de notificaciones, micrófono y grabación de pantalla.
5. Si macOS lo solicita, cierra y vuelve a abrir Quipu después de conceder grabación de pantalla.

La aplicación crea una ventana normal y un icono de onda en la barra de menús.

## Probar una grabación

1. Pulsa **Nueva grabación** en la ventana o **Iniciar grabación…** en la barra de menús.
2. Escribe los participantes separados por comas.
3. Confirma que avisaste o avisarás a los participantes.
4. Reproduce algún audio en la Mac y habla por el micrófono.
5. Detén la grabación desde la ventana o la barra de menús.
6. Abre **Reportes**, pulsa **Generar reportes** y elige una o varias plantillas.
7. Consulta también las pestañas **Transcripción** y **Audio**.

El audio se guarda en Application Support:

```text
~/Library/Application Support/Quipu/Sessions/<UUID>/
├── metadata.json
├── microphone.m4a
├── system-audio.m4a
├── transcript.json
├── transcript.txt
├── report.md
└── reports/
    └── <UUID-del-reporte>.md
```

Ambas fuentes se guardan como AAC en M4A fragmentado (el micrófono en mono, ~30 MB por hora). Si Quipu se cierra inesperadamente durante una grabación, solo se pierden los últimos segundos y la sesión puede recuperarse al volver a abrir la app. Las sesiones anteriores conservan su `microphone.caf` original.

Cada fuente comienza dentro del mismo flujo de inicio y conserva su propio archivo. No se mezcla ni se envía a servicios externos.

## Qué es real en este MVP

- App SwiftUI para barra de menús y ventana principal.
- Detección de aplicaciones de reunión compatibles mediante `NSWorkspace`, independiente de la interpretación de su interfaz.
- Detección opcional de contexto de reunión mediante la API de Accesibilidad de macOS: reunión activa, participantes visibles y estado de hablante cuando la aplicación lo expone.
- Notificación local cuando Teams aparece.
- Captura del micrófono mediante `AVAudioEngine`.
- Captura de audio del sistema mediante `ScreenCaptureKit` y escritura M4A con `AVAssetWriter`.
- Conversión local de cada pista a WAV mono de 16 kHz y transcripción real con `whisper.cpp`.
- Timestamps y etiquetas iniciales separadas: **Tú** para micrófono y **Hablante 1** para audio del sistema.
- Estado y nivel básico de cada fuente, duración y detención.
- Historial persistente, detalle, eliminación permanente, Finder y exportación Markdown.
- Participantes manuales y reasignación de etiquetas de hablante desde la transcripción.
- Importación de archivos de audio existentes mediante el selector nativo de macOS; recorren el mismo flujo de conversión y Whisper que una grabación nueva.
- Plantilla general incluida, plantillas personalizadas persistentes y selección múltiple después de transcribir.
- Varios reportes independientes por reunión, cada uno con una copia de la plantilla que lo generó.
- Motor de reportes configurable entre Codex CLI y Claude CLI.
- Codex usa `gpt-5.6-luna` con razonamiento `low`; Claude usa el modelo predeterminado de la cuenta con esfuerzo `low`.
- Diagnóstico de instalación y autenticación de ambos CLI. El proveedor elegido debe estar disponible para generar el reporte.

## Transcripción local

La configuración predeterminada detecta:

```text
/opt/homebrew/bin/whisper-cli
~/Library/Application Support/Quipu/Models/ggml-small.bin
```

Instalación manual equivalente:

```sh
brew install whisper-cpp
mkdir -p "$HOME/Library/Application Support/Quipu/Models"
curl -L 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin' \
  -o "$HOME/Library/Application Support/Quipu/Models/ggml-small.bin"
```

Opcionalmente, instala el modelo Silero de detección de voz (VAD). Si Quipu lo encuentra en la carpeta de modelos, whisper.cpp omite los silencios: la transcripción es más rápida y no inventa texto sobre tramos sin voz.

```sh
curl -L 'https://huggingface.co/ggml-org/whisper-vad/resolve/main/ggml-silero-v5.1.2.bin' \
  -o "$HOME/Library/Application Support/Quipu/Models/ggml-silero-v5.1.2.bin"
```

La pantalla previa a grabar valida ejecutable, modelo y tamaño, e indica si la detección de voz está activa. También puedes pulsar **Reprocesar** en una sesión existente que conserve sus audios.

También puedes usar **Importar audio** desde la ventana principal o la barra de menús. Quipu acepta los formatos de audio que AVFoundation puede abrir, copia el original a la carpeta de la sesión y lo etiqueta inicialmente como **Hablante 1**. Un archivo mezclado permite generar una transcripción completa y después ejecutar las plantillas elegidas, pero no identifica por sí solo los nombres de las distintas voces.

App Sandbox está desactivado porque el MVP ejecuta binarios externos (`whisper-cli`, `codex` y `claude`). Hardened Runtime, firma y permisos de micrófono permanecen activos. Para distribución, la siguiente iteración debería integrar los componentes necesarios dentro del bundle o mover el análisis a un servicio controlado.

## Qué sigue simulado

La diarización acústica es actualmente un adaptador passthrough. No hay identificación biométrica de voz. El protocolo de calendario sigue siendo un adaptador vacío y no bloquea el MVP.

## Contexto de aplicaciones de reunión

La integración de Accessibility está separada en capas para que no condicione el flujo principal:

- `AccessibilitySnapshotReader` convierte la interfaz de otra app en un árbol neutral y limitado.
- `MeetingApplicationAdapter` define el contrato que interpreta ese árbol para cada aplicación.
- `TeamsAccessibilityAdapter` contiene únicamente las reglas y textos propios de Microsoft Teams.
- `MeetingContextMonitor` descubre aplicaciones compatibles y publica observaciones sin conocer sus detalles.
- `ActivityBasedSpeakerAttributionService` cruza eventos temporales con Whisper y solo reemplaza etiquetas genéricas cuando la evidencia supera los umbrales conservadores.

Para probar Teams, abre **Quipu → Ajustes → Contexto de reuniones**, activa la integración, concede Accesibilidad y entra a una reunión. El panel muestra si detectó la reunión, cuántos participantes expone Teams y el hablante visible. Mantener abierto el panel de participantes de Teams puede mejorar el resultado. Si Teams no expone esos estados en una versión concreta, la captura, transcripción y edición manual continúan funcionando y la integración puede desactivarse desde el mismo ajuste.

Para soportar otra aplicación, agrega otro tipo que implemente `MeetingApplicationAdapter` y regístralo en `MeetingContextMonitor`; no es necesario modificar captura, persistencia, Whisper ni reportes.

## Reportes con Codex CLI

Quipu detecta estas ubicaciones:

```text
/opt/homebrew/bin/codex
/usr/local/bin/codex
```

También comprueba la sesión con `codex login status`. Si hace falta autenticar el CLI:

```sh
codex login
```

La generación se ejecuta de forma no interactiva y efímera con `gpt-5.6-luna`, esfuerzo `low`, sandbox de solo lectura y una salida JSON validada por esquema. Si Codex no está disponible o autenticado, la sesión conserva su audio, transcripción y reportes anteriores, y la plantilla puede reintentarse.

## Reportes con Claude CLI

Quipu también detecta Claude en `~/.local/bin/claude`, `/opt/homebrew/bin/claude` y `/usr/local/bin/claude`, y comprueba la sesión con `claude auth status`. Para iniciar sesión:

```sh
claude auth login
```

La ejecución usa el modo no interactivo, esfuerzo `low`, salida estructurada por esquema, sin herramientas y sin persistir la sesión. El proveedor se elige en **Quipu → Ajustes → Procesamiento** y la selección queda guardada. Cada reporte muestra la IA que realmente lo generó. No existe fallback local: si el CLI elegido falla, Quipu informa el error y permite reprocesar después.

## Arquitectura

- `Models`: sesión, segmentos, transcripción y reporte.
- `Services`: protocolos, almacenamiento, capturas y procesamiento.
- `ViewModels/AppModel`: máquina de estados y coordinación del flujo.
- `Views`: menú, consentimiento, historial y detalle.

Las dependencias se inyectan mediante los protocolos `AudioCaptureService`, `TranscriptionService`, `SpeakerDiarizationService`, `MeetingAnalysisService` y `MeetingRepository`.

## Pruebas y compilación

Desde la carpeta que contiene el proyecto:

```sh
xcodebuild -project Quipu.xcodeproj -scheme Quipu -destination 'platform=macOS' test
```

Las pruebas cubren persistencia/eliminación, generación de reporte, transiciones del estado de grabación y conversión de audio al WAV requerido por Whisper.

## Privacidad y limitaciones

- No hay telemetría ni analítica propia de Quipu.
- El audio y la transcripción con Whisper permanecen locales, pero el texto transcrito se envía a OpenAI o Anthropic cuando se elige Codex o Claude. La operación utiliza la cuenta y los límites del CLI correspondiente.
- La generación del reporte requiere Codex CLI o Claude CLI instalado y autenticado; no hay un generador alternativo por reglas.
- ScreenCaptureKit necesita el permiso de grabación de pantalla aunque Quipu descarte el video y conserve únicamente audio.
- La detección de Teams significa solamente que el proceso está abierto.
- Respeta la legislación aplicable y obtén consentimiento antes de grabar.
