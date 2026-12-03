# Architecture Decision Record: ADR-0273 - Critical I/O TempDir Isolation and UI State Assertions

## Status
Aprobado

## Context
Para asegurar la robustez de Tunner ante fallos de energía, corrupción de archivos de configuración, ataques de path traversal en symlinks y errores de transcodificación, se requiere una suite de pruebas exhaustiva basada en `Directory.systemTemp` y aserciones rigurosas de estado en componentes de UI.

## Decision
1. Implementar `test/features/persistence/a2_us_8_6_critical_io_and_ui_state_test.dart` cubriendo E/S crítica (`AtomicJsonFilePersistenceService`, `LocalDiskStudioFileSystemRepository`, `StemExportPersistenceService`, `LocalVocalTakeFileGateway`, `FfmpegAudioTranscoderService`) y aserciones de estado en UI (`ConcertPitchSelectorModal`, `PolyphonicSynthModal`).
2. Garantizar aislamiento estricto mediante directorios temporales únicos y limpieza con `addTearDown`.

## Consequences
- Cobertura de E/S crítica superior al 80%.
- Aserciones de estado reales en widgets de Flutter.
