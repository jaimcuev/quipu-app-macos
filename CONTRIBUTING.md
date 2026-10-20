# Contribuir a Quipu

Se aceptan issues y pull requests en español o inglés. Quipu está en desarrollo activo: las propuestas pequeñas y verificables son la mejor forma de empezar. La aceptación de cambios corresponde a los mantenedores; no hay plazos de respuesta garantizados.

## Preparar el entorno

1. Clona tu fork y abre `Quipu.xcodeproj` con Xcode 27.
2. Selecciona el scheme compartido **Quipu** y **My Mac**. El mínimo actual es macOS 26.6.
3. Para ejecutar en dispositivos con iCloud, configura tu equipo de desarrollo y tus propios identificadores según [desarrollo](docs/DEVELOPMENT.md).
4. Ejecuta `scripts/check.sh`. Las pruebas usan dobles y archivos temporales; no requieren claves, modelos ni cuentas de proveedores.

Para probar transcripción real, instala Whisper y descarga un modelo como indica el [README](README.md). Los reportes requieren un proveedor configurado por separado.

## Proponer cambios

- Busca issues existentes antes de abrir uno. Para cambios grandes de arquitectura o nuevos proveedores, describe primero el problema y el diseño propuesto en un issue.
- Crea una rama con un nombre descriptivo. Mantén cada PR centrado en un problema.
- Describe el comportamiento anterior, el nuevo y cómo lo comprobaste. Adjunta capturas cuando cambies la interfaz, sin datos de reuniones reales.
- Añade una prueba de regresión cuando corrijas errores de lógica, persistencia, cancelación o procesamiento. Para documentación o cambios visuales pequeños basta una comprobación adecuada al cambio.
- Actualiza documentación y traducciones cuando cambie el comportamiento público.

## Convenciones

- SwiftUI para interfaz; servicios detrás de protocolos e inyección de dependencias para el flujo de procesamiento.
- Evita trabajo de disco, red, audio o procesos bloqueantes en el actor principal. Respeta la cancelación y conserva los originales cuando una operación falle.
- Usa `Process` con argumentos separados; no interpolación de shell. No habilites herramientas de agentes para interpretar transcripciones.
- Mantén la compatibilidad de los archivos guardados o incluye una migración probada.
- Usa `Shared/Resources/Localizable.xcstrings` y `AppLanguage` para textos visibles. Comprueba español e inglés.
- No incluyas grabaciones, transcripciones privadas, tokens, perfiles de firma, modelos descargados ni archivos de usuario de Xcode. Usa datos sintéticos para pruebas.

## Seguridad y convivencia

Sigue el [código de conducta](CODE_OF_CONDUCT.md). Comunica vulnerabilidades mediante [SECURITY.md](SECURITY.md), sin publicar detalles en issues.

## Licencia de las contribuciones

Al enviar una contribución para incluirla en Quipu, la ofreces bajo Apache 2.0, como el resto del proyecto, salvo acuerdo explícito distinto. Conservas la titularidad de tu aportación. No envíes código o recursos que no tengas derecho a compartir; identifica sus licencias y atribuciones cuando correspondan.
