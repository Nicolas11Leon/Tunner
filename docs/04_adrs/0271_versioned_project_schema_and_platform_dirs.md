# ADR 0271: Versión de Esquema de Proyecto y Endurecimiento de Directorios y Transcodificación

- **Estado:** Aprobado
- **Fecha:** 2026-12-03
- **Fase Asociada:** Fase 2 (A2-US-8.5)

## Contexto
Los proyectos musicales debían asegurar una migración robusta de `schemaVersion` (v1 a v2), evitar fallos silenciosos escribiendo en `/tmp` cuando los directorios de plataforma no están configurados, prevenir bloqueos infinitos en transcodificación de audio con `ffmpeg`, y garantizar que los fallos de integridad SHA-256 no sean ocultados.

## Decisión
1. Requerir migración explícita en `TunnerProjectFileMigrator`.
2. Prohibir el fallback silencioso a `Directory.systemTemp` en `AtomicJsonFilePersistenceService` lanzando `StateError` explícito.
3. Incorporar `.timeout(const Duration(seconds: 30))` en `FfmpegAudioTranscoderService`.
4. Mantener la verificación estricta de `fileHashes` en `TunnerPackageCodecService`.

## Consecuencias
- Mayor robustez frente a archivos de proyecto obsoletos o corruptos.
- Cero comportamiento oculto o inseguro en almacenamiento local.
- Resiliencia ante bloqueos en procesos externos de audio.
