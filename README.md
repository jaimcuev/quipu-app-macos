# Quipu

Grabación de reuniones, transcripción y reportes en una app nativa de Mac, con un complemento de grabación para iPhone y iPad.

**Estado:** desarrollo activo, distribución desde el código fuente. La transcripción local es la opción predeterminada; la transcripción en la nube y los proveedores de reportes se configuran por separado. No se incluyen claves, modelos ni servicios de pago.

[Contribuir](CONTRIBUTING.md) · [Desarrollo](docs/DEVELOPMENT.md) · [Privacidad](PRIVACY.md) · [Seguridad](SECURITY.md) · [Código de conducta](CODE_OF_CONDUCT.md)

Quipu es un MVP nativo para macOS que graba reuniones en dos fuentes separadas, conserva todo localmente y permite generar varios reportes desde una misma transcripción. Una app complementaria para iPhone graba reuniones presenciales y las envía a la Mac por iCloud.

## Requisitos

- macOS 26.6 o posterior (mínimo del target actual).
- Xcode 27 para compilar este checkout (el deployment target es macOS 26.6).
- Permiso de micrófono.
- Permiso de **Privacidad y seguridad → Grabación de pantalla y audio del sistema**.
- Para transcripción local: `whisper.cpp` y un modelo GGML multilingüe. Como alternativa, puedes configurar una cuenta y API key de ElevenLabs para transcribir en la nube.
- Para los reportes: Codex, Claude o IBM Bob instalado y autenticado, o un CLI personalizado compatible. Grabar y transcribir no requiere generar reportes.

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

## iPhone

El target **QuipuMobile** es una app para iPhone y iPad que solo graba. La transcripción y los reportes siguen haciéndose en la Mac.

1. En el iPhone, pulsa **Nueva grabación**, graba y pulsa **Detener**. La grabación sigue con la pantalla bloqueada.
2. La grabación se copia a la carpeta `Inbox` del contenedor de iCloud `iCloud.com.morph.Quipu`.
3. Quipu para Mac la descarga al abrirse (o mientras está abierto), la guarda con el resto de sesiones como **Lista para procesar** y la borra de iCloud.
4. El iPhone muestra el estado de cada grabación: pendiente de subir, subiendo, esperando a la Mac o recibida en la Mac.

Solo pasan por iCloud las grabaciones hechas en iOS, y solo mientras están en tránsito; las de la Mac nunca se suben. El iPhone conserva su copia hasta que la eliminas.

iOS no permite captar el audio de otras apps, así que el iPhone graba únicamente su micrófono. Esa pista se trata como un audio importado: empieza etiquetada como **Hablante 1** y pyannote puede separar las voces.

Para ejecutarla, selecciona el scheme **QuipuMobile** y un iPhone. Las dos apps necesitan la capacidad de iCloud: la primera vez, Xcode registra el contenedor `iCloud.com.morph.Quipu` en la cuenta de desarrollador al firmar automáticamente. Ambos dispositivos deben usar la misma cuenta de iCloud, con iCloud Drive activado.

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

Cada fuente conserva su propio archivo; no se mezclan ni se envían a servicios externos salvo que se elija ElevenLabs como motor de transcripción (ver **Transcripción con ElevenLabs**). Con la transcripción en vivo activada, la sesión guarda además `live-transcript.json`. Al abrir la app también se eliminan los archivos temporales que Whisper, pyannote o la unión de grabaciones hayan dejado tras un cierre inesperado.

## Funciones

- App SwiftUI con ventana principal e icono en la barra de menús.
- Captura del micrófono con `AVAudioEngine` y del audio del sistema con `ScreenCaptureKit`, con nivel, silencio por fuente y aviso de fallo de escritura.
- Transcripción local con `whisper.cpp`. Las etiquetas iniciales son **Tú** (micrófono) y **Hablante 1** (audio del sistema). Las marcas de ruido que inventa Whisper, como `[MÚSICA]` o `(Risas)`, se descartan.
- Transcripción con ElevenLabs Scribe v2 como alternativa en la nube, tanto de los archivos grabados como **en vivo** durante la grabación (ElevenLabs Scribe v2 Realtime), enviando solo los tramos con voz.
- Reprocesado eligiendo pistas: ambas eliminando el eco del micrófono, ambas sin filtrar, solo micrófono o solo audio del sistema.
- Identificación local de hablantes con pyannote (opcional).
- Importación de archivos de audio existentes; recorren el mismo flujo que una grabación nueva.
- Unión de dos grabaciones en una sesión nueva, sin modificar las originales.
- Edición de la transcripción por segmento, con deshacer y rehacer, búsqueda, filtro por hablante y renombrado de hablantes.
- Plantilla general incluida y plantillas personalizadas con secciones propias. Varias plantillas se generan en paralelo (hasta tres a la vez) y cada reporte guarda una copia de la plantilla que lo generó.
- Proyectos con cliente opcional. Cada proyecto puede tener un **contexto vivo**: un documento que sintetiza todas sus llamadas y se actualiza solo cuando se procesa una llamada nueva del proyecto.
- Exportación del reporte en Markdown, la transcripción en texto y subtítulos SRT; también impresión y copia al portapapeles.
- Diagnóstico de instalación y autenticación de Whisper y de cada CLI en **Ajustes**.

## Idioma de la interfaz

**Ajustes → Idioma** permite elegir español, inglés o seguir el idioma del sistema. El cambio se aplica inmediatamente y se conserva entre aperturas. La app mantiene español como valor inicial para conservar el comportamiento de versiones anteriores. Si se elige el sistema y ninguno de sus idiomas preferidos es compatible, se usa español.

La opción **Conservar audio después de procesar** está en **Ajustes → Transcripción → Grabación y almacenamiento**. Ya no hay una sección General.

En iPhone, el menú del globo en la barra superior permite elegir el idioma de esa app. La elección de idioma es independiente en cada dispositivo.

El idioma de la interfaz no cambia el reconocimiento de audio ni traduce contenido guardado: los nombres, las transcripciones, las plantillas y los reportes existentes se conservan. El idioma de reconocimiento se configura en **Transcripción**; los prompts de los reportes mantienen su idioma actual.

Las traducciones están en el catálogo nativo `Shared/Resources/Localizable.xcstrings`, compartido por ambas apps. Incluye variantes de plural y preserva los valores interpolados. Para añadir un idioma, agrega sus traducciones al catálogo y su opción en `AppLanguage`.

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

## Transcripción con ElevenLabs

La transcripción es multiproveedor. Cada proveedor (`TranscriptionProvider`) declara si transcribe los archivos al terminar (batch), en vivo, o ambas cosas. **Ajustes → Transcripción** separa las dos elecciones:

- **Transcripción final**: Whisper local (predeterminado) o ElevenLabs Scribe v2. El idioma elegido solo aplica a ElevenLabs.
- **Transcripción en vivo**: desactivada (predeterminado) o ElevenLabs Scribe v2 Realtime. Cada fuente abre su propia conexión WebSocket, así que se conservan **Tú** y **Hablante 1** y siguen funcionando la limpieza de eco y pyannote.

Para no pagar silencios, cada fuente solo envía audio mientras tiene voz, con 0,3 s antes y 0,8 s después de cada frase (`VoiceGatedLiveTranscriptionSession`, independiente del proveedor). Si hablan los dos a la vez, se envían ambas fuentes. En el micrófono se descarta el eco de la llamada que entra por los parlantes: Quipu aprende cuánto se filtra y solo envía la voz que lo supera claramente. Como ElevenLabs cobra por minuto de audio recibido, una reunión cuesta aproximadamente su tiempo de habla y no dos veces su duración. El panel en vivo muestra cuánto audio se ha enviado.

Durante la grabación, el panel en vivo permite buscar en lo dicho y hacer **consultas** sobre la reunión ("¿qué se acordó hasta ahora?", "¿qué preguntó Ana?"). Las responde el proveedor de reportes elegido (Codex, Claude o Bob) con la transcripción hasta ese momento y, si existe, el contexto vivo del proyecto. Las respuestas no se guardan: se descartan al detener la grabación.
- **Al detener**: usar la transcripción en vivo como final, o volver a transcribir la grabación con el motor final.

El audio se sigue guardando en la Mac durante la grabación. Si la conexión se cae, Quipu reconecta y reenvía el tramo que aún no tenía texto. Si la transcripción en vivo queda incompleta (cortes largos, cuota agotada, API key rechazada), al detener se transcribe la grabación con el motor final.

Estos valores de **Ajustes → Transcripción** son predeterminados. En **Nueva grabación** puedes cambiar el motor final, el idioma, activar o desactivar la transcripción en vivo y elegir qué hacer al detener. Las opciones se guardan con esa sesión y se respetan al procesarla después, sin modificar tus ajustes. Sin transcripción en vivo, la grabación queda lista para procesarla cuando lo decidas.

La API key se guarda en el Llavero. Para desarrollo también se lee `ELEVENLABS_API_KEY` del entorno.

## Identificación de hablantes (opcional)

`LocalPyannoteDiarizationService` separa la pista del audio del sistema en **Hablante 1**, **Hablante 2**, etc. con pyannote, ejecutado de forma local. Necesita:

- Un entorno virtual en `~/Library/Application Support/Quipu/pyannote-venv` con `pyannote.audio` instalado.
- Aceptar la licencia de `pyannote/speaker-diarization-3.1` en Hugging Face y guardar el token en **Ajustes** (se almacena en el Llavero). El token solo se usa para descargar el modelo la primera vez.

**Ajustes** incluye las instrucciones de instalación. Si falta algún requisito o pyannote falla, la transcripción se conserva sin separar voces y la pestaña **Transcripción** indica el motivo.

## Reportes

El proveedor se elige en **Ajustes → IA generativa** y queda guardado; también puede cambiarse al generar cada reporte. Cada reporte muestra la IA que realmente lo generó. No existe generador local alternativo: si el CLI elegido falla, la sesión conserva su audio, transcripción y reportes anteriores, y la plantilla puede reintentarse.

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

Quipu busca `bob` en `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, las instalaciones globales de npm bajo `~/.nvm` y el `PATH`. La API key se guarda en **Ajustes → IA generativa** (Llavero) o se toma de la variable `BOB_API_KEY`. La ejecución es no interactiva, sin MCP ni subagentes, con salida JSON.

### CLI personalizado

**Ajustes → IA generativa → CLI personalizado** permite elegir un ejecutable y sus argumentos (uno por línea; los espacios dentro de cada argumento se conservan). Después puedes seleccionarlo como proveedor de reportes, consultas y contexto del proyecto.

El programa recibe por entrada estándar un prompt con la transcripción, la plantilla y el esquema JSON. Debe escribir únicamente el objeto JSON solicitado en la salida estándar y enviar sus diagnósticos a la salida de errores. Quipu valida las secciones y sus tipos antes de guardar el reporte. Los argumentos se pasan directamente al proceso, sin expansión de shell. Para CLI con otro formato de salida, usa un adaptador propio ya autenticado. La comprobación en Ajustes confirma que el ejecutable existe; la conexión se verifica al generar un reporte.

## Arquitectura

- `Models`: sesión, segmentos, transcripción, reportes, plantillas y proyectos.
- `Services`: protocolos, almacenamiento, capturas, transcripción, diarización, análisis y exportación.
- `ViewModels/AppModel`: máquina de estados y coordinación del flujo.
- `Views`: barra de menús, inicio de grabación, historial, detalle de sesión y ajustes.

El código común de modelos, almacenamiento, captura de micrófono y traducciones está en `Shared/`; `Quipu/` contiene la app de Mac y `QuipuMobile/` la de iOS. Consulta [desarrollo](docs/DEVELOPMENT.md) para compilación sin firma, estructura y configuración de iCloud en forks.

Las dependencias se inyectan mediante los protocolos `AudioCaptureService`, `TranscriptionService`, `LiveTranscriptionService`, `SpeakerDiarizationService`, `MeetingAnalysisService` y `MeetingRepository`.

## Pendiente

- No hay detección automática de aplicaciones de reunión (Teams, Zoom) ni lectura de su interfaz. `ActivityBasedSpeakerAttributionService` ya sabe cruzar eventos de hablante con la transcripción, pero hoy ninguna fuente produce esos eventos.
- El protocolo de calendario (`CalendarMeetingProvider`) existe, pero aún no tiene implementación.
- No hay identificación biométrica de voz entre reuniones.

## Pruebas y compilación

Desde la carpeta que contiene el proyecto:

```sh
scripts/check.sh
```

Las pruebas cubren persistencia y migración de sesiones, recuperación tras cierres inesperados, grabación AAC, conversión al WAV que requiere Whisper, filtrado de marcas de ruido, generación de reportes en paralelo, edición con deshacer y rehacer, proyectos, cancelación de procesos externos y transcripción en vivo (agrupación de palabras de Scribe, deduplicación de mensajes del realtime, conversión de audio y respaldo con el motor final).

## Privacidad y limitaciones

- No hay telemetría ni analítica propia de Quipu.
- El audio, la transcripción con Whisper y la identificación de hablantes con pyannote permanecen locales. Si se elige ElevenLabs para la transcripción final o en vivo, el audio se envía a ElevenLabs. El texto transcrito se envía a OpenAI, Anthropic o IBM cuando se elige Codex, Claude o Bob, con la cuenta y los límites del CLI correspondiente.
- ScreenCaptureKit necesita el permiso de grabación de pantalla aunque Quipu descarte el video y conserve únicamente audio.
- Respeta la legislación aplicable y obtén consentimiento antes de grabar.

## Comunidad y licencia

Se aceptan contribuciones, reportes de errores y propuestas en español o inglés. Consulta [CONTRIBUTING.md](CONTRIBUTING.md) antes de abrir un PR y usa datos sintéticos en ejemplos.

Quipu se distribuye bajo [Apache License 2.0](LICENSE). Consulta [NOTICE](NOTICE) y [THIRD_PARTY.md](THIRD_PARTY.md) para las atribuciones y condiciones de las herramientas externas. La licencia del proyecto no incluye cuentas, créditos ni derechos sobre contenido de terceros.
