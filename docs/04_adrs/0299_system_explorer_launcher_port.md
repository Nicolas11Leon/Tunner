# Architecture Decision Record (ADR) 0299: Puerto de launcher del explorador del sistema

- **Estado:** Propuesto
- **Fecha:** 2026-12-13
- **Contexto:** ARCH-12 / #636 revisado

## Contexto

La selección de archivos ya dispone de `IPlatformFileGateway.pickFile()`. Abrir un directorio en el explorador se expresa como callback opcional mientras `LocalDiskStudioFileSystemRepository` contiene `Process.start` y la selección de comandos para Linux, macOS y Windows. Esto mezcla confinamiento de workspace con detalles de plataforma y dificulta pruebas que no lancen procesos.

## Decisión

Formalizar `ISystemExplorerLauncher` en dominio e implementar el lanzamiento por plataforma en infraestructura. El repositorio valida y normaliza la ruta antes de delegar; no decide nombres de procesos. Mantener `IPlatformFileGateway` como puerto existente para selección de archivos y no duplicarlo con otro contrato.

## Consecuencias

- Las pruebas pueden usar un launcher falso determinista y verificar el destino seguro.
- La selección de comandos se concentra en infraestructura y se puede cambiar sin alterar el dominio.
- El composition root debe inyectar la implementación de plataforma.
- Plataforma no soportada y errores de inicio continúan devolviendo `false` con log de advertencia.
- No se añaden dependencias ni se cambia el sandbox del workspace.
