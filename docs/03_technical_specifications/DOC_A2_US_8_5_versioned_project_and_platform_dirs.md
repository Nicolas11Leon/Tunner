# Especificación Técnica: Formato de Proyecto Versionado y Directorios de Plataforma (`DOC-A2-US-8.5`)

- **ID del Documento:** `DOC-A2-US-8.5`
- **Título Oficial:** Especificación Técnica de Migración de Esquemas y Endurecimiento de Seguridad en E/S
- **Estado:** Aprobado
- **Fase Asociada:** Fase 2 (A2-US-8.5)

## 1. Resumen Ejecutivo
Esta especificación detalla la arquitectura para la migración explícita de proyectos v1 a v2 (`schemaVersion`), la prevención de fallos silenciosos por uso de `/tmp` en servicios de persistencia, la incorporación de timeouts robustos en `FfmpegAudioTranscoderService`, y la verificación criptográfica estricta de integridad SHA-256 sin omitir errores.

## 2. Requerimientos Técnicos
- **SEC-05 / SEC-09:** Validación estricta de integridad SHA-256 en paquetes de proyecto `.tunner`.
- **SEC-12:** Eliminación de fallos silenciosos a directorios temporales (`Directory.systemTemp`) cuando fallan o faltan proveedores de directorio de soporte.
- **SEC-15:** Control de tiempos de ejecución (`timeout`) y aislamiento de procesos externos (`ffmpeg`).

## 3. Componentes Involucrados
1. `TunnerProjectFileMigrator`: Migración in-memory y en disco con respaldo `.bak`.
2. `AtomicJsonFilePersistenceService`: Lanzamiento de `StateError` ante ausencia de proveedor de directorio.
3. `FfmpegAudioTranscoderService`: Timeout de 30 segundos en `Process.run`.
4. `TunnerPackageCodecService`: Verificación de `fileHashes` frente al manifiesto.
