# Especificación Técnica: DOC-A2-US-8.6 - Tests de E/S Crítica y UI con Aserciones de Estado

## 1. Arquitectura y Componentes Involucrados
- **Persistencia JSON y Atómica:** `AtomicJsonFilePersistenceService`, `JsonLocalPersistenceService`, `AtomicFileWriter`.
- **Sistema de Archivos y POSIX:** `LocalDiskStudioFileSystemRepository`, `WorkspacePathGuard`.
- **Exportación y Tomas Vocales:** `StemExportPersistenceService`, `LocalVocalTakeFileGateway`.
- **Transcodificación:** `FfmpegAudioTranscoderService`.
- **UI State & ViewModels:** `TunerViewModel`, `ConcertPitchSelectorModal`, `PolyphonicSynthModal`.

## 2. Requisitos de Cobertura y Aislamiento (`TEST-02` y `TEST-03`)
- Uso riguroso de `Directory.systemTemp` en cada suite de pruebas con limpieza explícita en `tearDown` / `addTearDown`.
- Aserciones de estado de UI comprobando valores numéricos, estados de ViewModels y reactividad de widgets en lugar de aserciones de humo superficiales (`findsOneWidget`).
