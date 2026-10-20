# Desarrollo

## Entorno y estructura

- Xcode 27; macOS 26.6 o posterior para ejecutar la app actual.
- iOS/iPadOS 26.0 o posterior para el complemento móvil.
- No hay dependencias Swift Package Manager de terceros en el proyecto actual. Whisper, los CLIs de análisis y pyannote se configuran fuera de la compilación.

```text
Quipu/          # SwiftUI de Mac, AppModel y servicios exclusivos de macOS
QuipuMobile/    # Grabación de micrófono y entrega por iCloud en iOS
Shared/         # Modelos, almacenamiento, captura de micrófono y traducciones
QuipuTests/     # Pruebas con Swift Testing
QuipuUITests/   # Target de UI de Xcode, fuera del scheme de pruebas compartido
scripts/        # Comprobaciones reproducibles
```

`AppModel` coordina grabación, procesamiento y reportes. Los servicios se inyectan mediante los protocolos de `Shared/Services/ServiceProtocols.swift`. `MeetingProcessingPipeline` prepara audio, transcribe y aplica la diarización opcional. `LocalMeetingRepository` serializa las sesiones mediante un actor y mantiene compatibilidad con metadatos antiguos.

Los archivos se escriben de forma atómica individualmente; no hay una transacción de disco que abarque toda una sesión. Conserva una copia de sesiones importantes antes de probar migraciones.

## Compilar y probar

```sh
scripts/check.sh
scripts/check.sh mobile
scripts/check.sh release
```

El primer comando ejecuta el target `QuipuTests` en Mac; `mobile` compila para un simulador genérico de iOS y `release` compila Mac en Release. Se desactiva la firma y se usa DerivedData temporal, por lo que no se requieren certificados para estas comprobaciones. El build sin firma no verifica iCloud ni permisos de grabación.

Para abrir la app, usa Xcode con tu firma de desarrollo y concede los permisos de micrófono y audio del sistema. Las pruebas automatizadas no cubren una reunión real ni llamadas a proveedores de pago. El scheme compartido no ejecuta el target de UI, que todavía contiene ejemplos iniciales.

## Firma e iCloud en un fork

El proyecto conserva sus identificadores actuales para no romper datos ni el Llavero de instalaciones existentes. Los IDs de equipo y bundle no son credenciales, pero un fork no puede asumir acceso al contenedor de otro equipo.

1. Selecciona tu equipo en **Signing & Capabilities** de los targets que ejecutes.
2. Usa identificadores de bundle que puedas registrar.
3. Para probar iCloud, registra un contenedor propio y cambia el ID tanto en los entitlements de Mac/iOS como en `ICloudInbox.containerIdentifier`.
4. Usa la misma cuenta de iCloud en ambos dispositivos y activa iCloud Drive.

No subas perfiles de aprovisionamiento, certificados ni claves privadas. La compilación sin firma para un simulador solo comprueba el código; la sincronización necesita dispositivos y capacidades correctamente firmadas.

## Traducciones y datos de prueba

El catálogo compartido está en `Shared/Resources/Localizable.xcstrings`. Las pruebas verifican traducciones e interpolaciones en español e inglés. Usa grabaciones propias de prueba y texto sintético; no adjuntes reuniones privadas al repositorio.

## Grafo opcional

`AGENTS.md` describe la navegación con graphify cuando existe un grafo local. No es una dependencia del build. Si modificas código en un checkout que lo usa, ejecuta `graphify update .`. Los resultados generados y las instalaciones locales de skills se excluyen del árbol público.

## Integración continua

El workflow usa la imagen `xcode-27`, que GitHub documenta actualmente como preview: [anuncio oficial](https://github.com/actions/runner-images/issues/14404). Ejecuta pruebas de Mac y builds Release de Mac e iOS sin secretos ni firma. Un resultado local no sustituye la primera ejecución del workflow en GitHub.

El job de secretos ejecuta Gitleaks con una versión y checksum fijados sobre el historial completo del checkout. `.gitleaksignore` contiene únicamente fingerprints de falsos positivos históricos verificados: hashes del índice de graphify. No excluye rutas completas. Para una revisión local con Gitleaks instalado:

```sh
gitleaks git --redact --log-opts=--all .
```

Este comando no cubre cambios sin commit; revísalos también antes de publicar. Eliminar un archivo del árbol actual no lo elimina del historial.

La evidencia de la preparación inicial, sus límites y las comprobaciones manuales pendientes están en [RELEASE_READINESS.md](RELEASE_READINESS.md).
