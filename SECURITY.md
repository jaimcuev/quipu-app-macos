# Seguridad

## Versiones atendidas

Durante esta etapa se revisan problemas de seguridad de la versión actual de la rama predeterminada. No hay un calendario de soporte ni mantenimiento garantizado de versiones antiguas.

## Comunicar una vulnerabilidad

Usa **Security → Advisories → Report a vulnerability** en [el repositorio](https://github.com/jaimcuev/quipu-app-macos/security/advisories/new) cuando esté habilitado el reporte privado. No abras un issue público con pasos de explotación, credenciales o contenido de reuniones.

Si el botón no está disponible, solicita un canal privado al mantenedor por los medios publicados en su [perfil](https://github.com/jaimcuev). También puedes abrir un issue que solo solicite un contacto privado, sin revelar el problema. No hay plazos de respuesta garantizados.

Incluye el commit o versión, macOS/iOS y Xcode usados, una reproducción mínima con datos sintéticos, el impacto y cualquier mitigación conocida. Nunca adjuntes tokens válidos ni grabaciones de terceros. Coordina la publicación de los detalles con el mantenedor.

## Límites de seguridad

- La app de Mac no usa App Sandbox porque ejecuta herramientas externas. Un ejecutable configurado tiene los permisos del usuario; instala únicamente herramientas de confianza.
- El CLI personalizado recibe transcripción e instrucciones por stdin y puede ejecutar lo que permita tu cuenta. Sus argumentos se guardan en preferencias: no los uses para guardar secretos.
- El audio y los documentos locales no tienen cifrado adicional propio de Quipu. La protección depende de tu cuenta, los permisos del sistema y el cifrado del dispositivo.
- Las claves configuradas se guardan en el Llavero; también se admiten algunas variables de entorno para desarrollo. No deben aparecer en issues, logs ni capturas.
- Los proveedores externos tienen sus propios mecanismos de autenticación, retención y privacidad. Consulta [PRIVACY.md](PRIVACY.md).

Los errores de transcripción y los reportes inexactos deben reportarse como bugs ordinarios, salvo que impliquen una vulnerabilidad.
