# Quipu

Quipu es un MVP nativo para macOS que graba reuniones en dos fuentes separadas, conserva todo localmente y permite generar varios reportes desde una misma transcripción.

## Requisitos

- macOS 26 o posterior.
- Xcode 27 para compilar este checkout (el deployment target es macOS 26.6).
- Permiso de micrófono.
- Permiso de **Privacidad y seguridad → Grabación de pantalla y audio del sistema**.
- `whisper.cpp` y un modelo GGML multilingüe para la transcripción real.
- Para los reportes, al menos uno de estos CLI instalado y autenticado: Codex, Claude o IBM Bob.

## Ejecutar

1. Abre `Quipu.xcodeproj` en Xcode.
2. Selecciona el scheme **Quipu** y el destino **My Mac**.
3. Pulsa **Run** (`⌘R`).
4. Acepta las solicitudes de micrófono y grabación de pantalla.
5. Si macOS lo solicita, cierra y vuelve a abrir Quipu después de conceder grabación de pantalla.

La aplicación crea una ventana normal y un icono de onda en la barra de menús.

## Probar una grabación

1. Pulsa **Nueva grabación** en la ventana o **Iniciar grabación…** en la barra de menús.
2. Escribe los participantes separados por comas.
3. Confirma que avisaste o avisarás a los participantes.
4. Reproduce algún audio en la Mac y habla por el micrófono.
5. Detén la grabación desde la ventana o la barra de menús.
6. Pulsa **Transcribir y generar** y elige qué pistas usar.
7. Abre **Reportes**, pulsa **Generar reportes** y elige una o varias plantillas.
8. Consulta también las pestañas **Transcripción** y **Audio**.

Durante la grabación puedes silenciar cada fuente por separado. Quipu avisa si una fuente lleva más de un minuto sin señal audible o si deja de poder escribirse en disco.

## Almacenamiento

Todo se guarda en Application Support:

```text
~/Library/Application Support/Quipu/
├── Models/                      # modelos de whisper.cpp
├── pyannote-venv/               # opcional, identificación de hablantes
└── Sessions/<UUID>/
    ├── metadata.json            # datos de la sesión y reportes (sin la transcripción)
    ├── microphone.m4a
    ├── system-audio.m4a
    ├── transcript.json
    ├── transcript.txt
    ├── report.md                # último reporte generado
    └── reports/
        └── <UUID-del-reporte>.md
```

Ambas fuentes se graban como AAC en M4A fragmentado (el micrófono en mono, unos 30 MB por hora). Si Quipu se cierra inesperadamente durante una grabación, solo se pierden los últimos segundos: al volver a abrir la app, la sesión aparece lista para procesar. Las sesiones creadas por versiones anteriores conservan su `microphone.caf` original, y su `metadata.json` se aligera automáticamente la primera vez que se abren.

Cada fuente conserva su propio archivo; no se mezclan ni se envían a servicios externos. Al abrir la app también se eliminan los archivos temporales que Whisper, pyannote o la unión de grabaciones hayan dejado tras un cierre inesperado.

## Funciones

- App SwiftUI con ventana principal e icono en la barra de menús.
- Captura del micrófono con `AVAudioEngine` y del audio del sistema con `ScreenCaptureKit`, con nivel, silencio por fuente y aviso de fallo de escritura.
- Transcripción local con `whisper.cpp`. Las etiquetas iniciales son **Tú** (micrófono) y **Hablante 1** (audio del sistema). Las marcas de ruido que inventa Whisper, como `[MÚSICA]` o `(Risas)`, se descartan.
- Reprocesado eligiendo pistas: ambas eliminando el eco del micrófono, ambas sin filtrar, solo micrófono o solo audio del sistema.
- Identificación local de hablantes con pyannote (opcional).
- Importación de archivos de audio existentes; recorren el mismo flujo que una grabación nueva.
- Unión de dos grabaciones en una sesión nueva, sin modificar las originales.
- Edición de la transcripción por segmento, con deshacer y rehacer, búsqueda, filtro por hablante y renombrado de hablantes.
- Plantilla general incluida y plantillas personalizadas con secciones propias. Varias plantillas se generan en paralelo (hasta tres a la vez) y cada reporte guarda una copia de la plantilla que lo generó.
- Proyectos con cliente opcional. Cada proyecto puede tener un **contexto vivo**: un documento que sintetiza todas sus llamadas y se actualiza solo cuando se procesa una llamada nueva del proyecto.
- Exportación del reporte en Markdown, la transcripción en texto y subtítulos SRT; también impresión y copia al portapapeles.
- Diagnóstico de instalación y autenticación de Whisper y de cada CLI en **Ajustes**.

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

La pantalla previa a grabar valida ejecutable, modelo y tamaño. También puedes reprocesar una sesión existente que conserve sus audios.

**Importar audio** está disponible en la ventana principal y en la barra de menús. Quipu acepta los formatos que AVFoundation puede abrir, copia el original a la carpeta de la sesión y lo etiqueta inicialmente como **Hablante 1**. Un archivo mezclado permite una transcripción completa, pero no identifica por sí solo las distintas voces.

App Sandbox está desactivado porque el MVP ejecuta binarios externos (`whisper-cli`, `codex`, `claude`, `bob` y el Python de pyannote). Hardened Runtime, firma y permisos de micrófono permanecen activos. Para distribución, la siguiente iteración debería integrar los componentes necesarios dentro del bundle o mover el análisis a un servicio controlado.

> Se evaluó la detección de voz (VAD) de whisper.cpp con el modelo Silero sobre grabaciones reales: fue entre 15 y 22 % más lenta y, en tramos de ruido de fondo, generó frases inventadas con apariencia de diálogo en lugar de las marcas `[MÚSICA]`, más fáciles de descartar. Por eso no se usa.

## Identificación de hablantes (opcional)

`LocalPyannoteDiarizationService` separa la pista del audio del sistema en **Hablante 1**, **Hablante 2**, etc. con pyannote, ejecutado de forma local. Necesita:

- Un entorno virtual en `~/Library/Application Support/Quipu/pyannote-venv` con `pyannote.audio` instalado.
- Aceptar la licencia de `pyannote/speaker-diarization-3.1` en Hugging Face y guardar el token en **Ajustes** (se almacena en el Llavero). El token solo se usa para descargar el modelo la primera vez.

**Ajustes** incluye las instrucciones de instalación. Si falta algún requisito o pyannote falla, la transcripción se conserva sin separar voces y la pestaña **Transcripción** indica el motivo.

## Reportes

El proveedor se elige en **Ajustes → Procesamiento** y queda guardado; también puede cambiarse al generar cada reporte. Cada reporte muestra la IA que realmente lo generó. No existe generador local alternativo: si el CLI elegido falla, la sesión conserva su audio, transcripción y reportes anteriores, y la plantilla puede reintentarse.

### Codex CLI

Quipu detecta `/opt/homebrew/bin/codex` y `/usr/local/bin/codex`, y comprueba la sesión con `codex login status`. Para autenticar:

```sh
codex login
```

La generación es no interactiva y efímera, con `gpt-5.6-luna`, esfuerzo `low`, sandbox de solo lectura y salida JSON validada por esquema.

### Claude CLI

Quipu detecta Claude en `~/.local/bin/claude`, `/opt/homebrew/bin/claude` y `/usr/local/bin/claude`, y comprueba la sesión con `claude auth status`. Para iniciar sesión:

```sh
claude auth login
```

La ejecución usa el modelo predeterminado de la cuenta, esfuerzo `low`, salida estructurada por esquema, sin herramientas y sin persistir la sesión.

### IBM Bob CLI

Quipu busca `bob` en `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, las instalaciones globales de npm bajo `~/.nvm` y el `PATH`. La API key se guarda en **Ajustes → General** (Llavero) o se toma de la variable `BOB_API_KEY`. La ejecución es no interactiva, sin MCP ni subagentes, con salida JSON.

## Arquitectura

- `Models`: sesión, segmentos, transcripción, reportes, plantillas y proyectos.
- `Services`: protocolos, almacenamiento, capturas, transcripción, diarización, análisis y exportación.
- `ViewModels/AppModel`: máquina de estados y coordinación del flujo.
- `Views`: barra de menús, inicio de grabación, historial, detalle de sesión y ajustes.

Las dependencias se inyectan mediante los protocolos `AudioCaptureService`, `TranscriptionService`, `SpeakerDiarizationService`, `MeetingAnalysisService` y `MeetingRepository`.

## Pendiente

- No hay detección automática de aplicaciones de reunión (Teams, Zoom) ni lectura de su interfaz. `ActivityBasedSpeakerAttributionService` ya sabe cruzar eventos de hablante con la transcripción, pero hoy ninguna fuente produce esos eventos.
- El protocolo de calendario (`CalendarMeetingProvider`) existe, pero aún no tiene implementación.
- No hay identificación biométrica de voz entre reuniones.

## Pruebas y compilación

Desde la carpeta que contiene el proyecto:

```sh
xcodebuild -project Quipu.xcodeproj -scheme Quipu -destination 'platform=macOS' test
```

Las pruebas cubren persistencia y migración de sesiones, recuperación tras cierres inesperados, grabación AAC, conversión al WAV que requiere Whisper, filtrado de marcas de ruido, generación de reportes en paralelo, edición con deshacer y rehacer, proyectos y cancelación de procesos externos.

## Privacidad y limitaciones

- No hay telemetría ni analítica propia de Quipu.
- El audio, la transcripción con Whisper y la identificación de hablantes con pyannote permanecen locales. El texto transcrito se envía a OpenAI, Anthropic o IBM cuando se elige Codex, Claude o Bob, con la cuenta y los límites del CLI correspondiente.
- ScreenCaptureKit necesita el permiso de grabación de pantalla aunque Quipu descarte el video y conserve únicamente audio.
- Respeta la legislación aplicable y obtén consentimiento antes de grabar.
