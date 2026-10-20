# Revisión previa a la apertura del repositorio

Fecha: 20 de octubre de 2026. Base de referencia: `71576d0`, más el árbol de trabajo existente y los cambios de preparación. La revisión incluye los cambios previos de iOS, transcripción en vivo, CLI personalizado y traducciones; no constituye una certificación de ausencia de defectos.

## Resultado comprobado

| Comprobación | Resultado |
| --- | --- |
| `scripts/check.sh` | 60 métodos de prueba, 66 ejecuciones incluyendo parámetros: todas pasan. |
| `scripts/check.sh release` | Compilación Release de Mac correcta para arm64 y x86_64, sin firma. |
| `scripts/check.sh mobile` | Compilación Release para simulador iOS correcta, sin firma. |
| Gitleaks 8.30.1, historial de todas las referencias locales | 46 commits; ninguna detección pendiente tras verificar diez falsos positivos. |
| Gitleaks 8.30.1, snapshot del código público actual incluyendo archivos nuevos | Sin detecciones. No se incluyeron artefactos locales ignorados. |
| Whisper real | Audio sintético en español convertido a WAV mono de 16 kHz, transcrito con `whisper-cli` y el modelo local `ggml-small.bin`; salida JSON generada correctamente. |
| Configuración | Plist del proyecto, XML de schemes, sintaxis del script, YAML y enlaces Markdown locales correctos. |
| `git diff --check` e índice | Sin errores de whitespace. |

Entorno: Xcode 27.0, macOS 27.0.1, Mac arm64. Las pruebas de Mac se ejecutaron con el runner de Xcode fuera del sandbox del asistente. Los builds sin firma no verifican aprovisionamiento ni distribución. Xcode emitió un aviso de extracción de metadatos de App Intents porque la app no usa ese framework; no hubo errores de compilación.

La prueba real de Whisper utilizó una frase sintetizada por macOS, sin grabaciones personales ni llamadas de red. Reconoció la frase y escribió «Kipu» para «Quipu», un ejemplo de que nombres propios y resultados deben revisarse. Esta comprobación del CLI no verifica la captura de audio ni la navegación de la app.

Los diez falsos positivos de Gitleaks eran valores de hashes en versiones históricas de `graphify-out/cache/stat-index.json`. Se comparó cada valor detectado con los hashes de ese JSON. `.gitleaksignore` contiene sus fingerprints exactos; no se han excluido rutas completas. El escaneo complementario por patrones examinó 644 blobs históricos. Estos escaneos no garantizan detectar todas las clases de secretos ni cubren referencias remotas que no estén disponibles localmente.

## Correcciones de esta preparación

- **Carga de sesiones:** se exige que el UUID de los metadatos corresponda al de la carpeta. Una copia de metadatos bajo otra carpeta ya no provoca IDs duplicados al reconstruir el diccionario de sesiones.
- **Rutas de audio:** se rechazan nombres que salen de la carpeta de sesión y enlaces simbólicos. Los archivos originales no se eliminan; una sesión inválida se omite al cargarla.
- **Importación de iCloud:** se valida la copia en staging antes de convertirla en la sesión definitiva. Si ya existe un destino local ilegible, la importación falla conservando el Inbox, en lugar de tratarlo como una entrega completada y borrar el origen. Una copia rechazada puede corregirse y reintentarse.
- **Reportes con IDs repetidos:** la comparación con el caché ya no usa un inicializador que termina el proceso ante claves duplicadas.
- **Build de colaboradores:** se comparte el scheme móvil y se proporcionan comandos sin firma para pruebas y compilaciones.
- **Repositorio:** se incorporan licencia Apache 2.0, NOTICE, documentación de terceros, contribución, convivencia, privacidad, seguridad, plantillas y CI. Se excluyen del índice los grafos generados, skills locales y configuración personal de Xcode, conservando sus archivos en disco. El historial no se ha reescrito y sigue conteniendo versiones antiguas de esos archivos.

Se añadieron tres pruebas de regresión para carga de datos inválidos, rechazo y reintento de importaciones y conservación del origen ante un destino ilegible. Las pruebas existentes cubren persistencia y migraciones, recuperación, audio sintético, generación, cancelación, traducciones y transcripción en vivo con dobles.

## Pendiente antes de anunciar la primera versión

Estas comprobaciones necesitan una sesión interactiva y, en algunos casos, cuentas o dispositivos reales. No se marcaron como realizadas por haber compilado el código.

- [ ] Hacer una grabación corta propia con micrófono y audio del sistema; comprobar permisos, silencios por fuente, reproducción y recuperación después de cerrar la app durante la grabación.
- [ ] Transcribir ese audio con el modelo Whisper instalado; revisar marcas de tiempo, selección de pistas y calidad del resultado.
- [ ] Probar al menos el proveedor de reportes que se anuncie como validado, incluyendo autenticación fallida, cancelación y conservación de resultados anteriores.
- [ ] Si se anuncia ElevenLabs, probar transcripción final y en vivo con una cuenta real, reconexión y fallback después de un corte de red. Las pruebas actuales no comprueban el contrato vigente del servicio remoto.
- [ ] Si se anuncia iCloud, probar iPhone → Mac con firma válida, pantalla bloqueada, conexión interrumpida y entrega repetida. La compilación del simulador y los tests del Inbox local no cubren la sincronización de Apple.
- [ ] Ejecutar y confirmar el primer workflow en GitHub tras subir una rama de revisión. La imagen `xcode-27` es preview; su disponibilidad puede variar.
- [ ] Activar el reporte privado de vulnerabilidades cuando GitHub lo permita para el repositorio público y comprobar que el enlace de SECURITY funciona. [Instrucciones oficiales](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/configure-vulnerability-reporting/configure-for-a-repository).
- [ ] Revisar el diff completo, incluidos los cambios que ya estaban en desarrollo, y crear el commit o PR de preparación. Los nuevos archivos deben incluirse al subir.
- [ ] Decidir si la primera entrega será solo código fuente o también un binario. Un binario para terceros requiere su propia verificación de firma, notarización e instalación en una Mac limpia.
- [ ] Confirmar la visibilidad pública y publicar solo después de esta revisión. No se ha cambiado la visibilidad ni subido commits durante esta preparación.

## Mejoras siguientes

1. Sustituir los ejemplos del target de UI por smoke tests reales de inicio, navegación y ajustes con almacenamiento aislado. Hoy no se ejecutan desde el scheme compartido.
2. Reducir gradualmente las responsabilidades de `AppModel` separando coordinación de grabación, biblioteca y generación, manteniendo las pruebas de comportamiento.
3. Mostrar errores de escritura del Llavero en la UI: actualmente el adaptador no devuelve los códigos de fallo de `SecItemAdd` y `SecItemUpdate` a quien lo usa.
4. Reforzar la recuperación de escrituras interrumpidas entre los distintos archivos de una sesión: cada archivo se guarda atómicamente, pero el conjunto no es una transacción.
5. Validar instalación y onboarding en un fork sin herramientas preinstaladas y añadir capturas públicas con datos sintéticos.

Estas mejoras ayudan a consolidar el proyecto; no se han mezclado con una reestructuración extensa durante la preparación de apertura.
