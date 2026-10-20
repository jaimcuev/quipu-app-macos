# Privacidad y datos

Quipu no incorpora telemetría ni analítica propia. El destino de los datos depende de las funciones que actives.

| Función | Datos y destino |
| --- | --- |
| Grabación en Mac e importación | Audio y metadatos en Application Support de tu Mac. |
| Whisper local | Audio procesado por `whisper.cpp` en tu equipo. La descarga del modelo usa Hugging Face. |
| Diarización local | Audio procesado por pyannote en tu equipo. La instalación y descarga de modelos contactan sus repositorios; el modelo puede requerir un token y aceptar condiciones. |
| ElevenLabs final | Audio de las pistas seleccionadas enviado a ElevenLabs. |
| ElevenLabs en vivo | Tramos de audio detectados como voz enviados a ElevenLabs durante la grabación. El detector puede incluir ruido o eco. |
| Reportes, preguntas en vivo y contexto del proyecto | Transcripción y contexto incluidos en el prompt entregados al CLI elegido. Codex, Claude y Bob pueden enviarlos a los servicios de sus proveedores con tu cuenta. Un CLI personalizado determina su propio destino. |
| App de iPhone/iPad | Grabaciones enviadas al contenedor de iCloud configurado para entregarlas a la Mac. La Mac elimina su copia del Inbox después de importarla; el iPhone conserva su copia hasta que la borres. |
| Exportar, copiar o imprimir | Archivos o texto entregados al destino que elijas. |

## Conservación

Las sesiones de Mac se guardan en `~/Library/Application Support/Quipu/Sessions/`. Incluyen audio, transcripciones, reportes y metadatos. Los proyectos y las plantillas también se conservan en Application Support. Puede haber archivos temporales durante el procesamiento; la app intenta limpiarlos al finalizar y al volver a abrirse después de una interrupción.

Desactivar **Conservar audio después de procesar** elimina las pistas originales de una sesión tras un procesamiento exitoso. No elimina transcripciones, reportes, exportaciones ni copias hechas por otras aplicaciones. Eliminar una sesión en la Mac no elimina su copia del iPhone. Las preguntas en vivo y sus respuestas no se guardan como parte de la sesión.

La app no ofrece borrado seguro ni controla backups de macOS, iCloud o servicios externos. Los datos locales no tienen cifrado adicional de Quipu; usa las protecciones de tu dispositivo y una cuenta apropiada para su sensibilidad.

## Uso de servicios externos

Los costes, límites, retención y uso de datos dependen de tu cuenta y de los términos de cada proveedor. Usar transcripción local no vuelve locales los reportes de un proveedor remoto. Comprueba el proveedor antes de procesar contenido sensible y evita guardar claves en argumentos de un CLI personalizado.

Informa a quienes participen y obtén el consentimiento necesario antes de grabar. Revisa los resultados de IA antes de usarlos: la transcripción, los hablantes y los acuerdos generados pueden contener errores.
