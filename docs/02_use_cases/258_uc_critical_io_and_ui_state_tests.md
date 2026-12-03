# Caso de Uso: A2-US-8.6 - Tests de E/S Crítica y Tests de UI con Aserciones de Estado (`UC-258`)

## 1. Resumen y Objetivos
Este caso de uso formaliza la estrategia de validación integral para la E/S crítica de archivos (escritura atómica, persistencia JSON local robusta con cuarentena ante corrupción, pasarela POSIX de workspace, pasarelas de tomas vocales WAV y transcodificación FFmpeg simulada/aislada) y las pruebas de UI con aserciones rigurosas de estado en ViewModels y widgets interactivos.

---

## 2. Diagrama de Actores y Casos de Uso (Mermaid)

```mermaid
flowchart TD
    QA[Ingeniero QA / CI Pipeline] -->|Ejecuta| TestSuite[a2_us_8_6_critical_io_and_ui_state_test.dart]
    
    subgraph E/S Crítica (TEST-02)
        TestSuite -->|Valida| AtomicJson[AtomicJsonFilePersistenceService & JsonLocalPersistenceService]
        TestSuite -->|Valida| StudioFS[LocalDiskStudioFileSystemRepository & PosixFileGateway]
        TestSuite -->|Valida| StemExport[StemExportPersistenceService & LocalVocalTakeFileGateway]
        TestSuite -->|Valida| FfmpegTranscoder[FfmpegAudioTranscoderService (Mock Runner)]
    end

    subgraph Aserciones de Estado UI (TEST-03)
        TestSuite -->|Valida| ConcertPitch[ConcertPitchSelectorModal & TunerViewModel]
        TestSuite -->|Valida| PolySynth[PolyphonicSynthModal & Voice Pool State]
    end
```

---

## 3. Diagrama de Secuencia de E/S Crítica y Cuarentena

```mermaid
sequenceDiagram
    participant Test as Test Suite
    participant Svc as AtomicJsonFilePersistenceService
    participant Disk as Directory.systemTemp
    participant Quarantined as Archivo .corrupt-<ts>

    Test->>Svc: loadSettings() con archivo corrupto / vacio
    Svc->>Disk: Lee contenido del archivo JSON
    Disk-->>Svc: Retorna contenido malformado / corrupto
    Svc->>Disk: _quarantineCorruptFile() renombra archivo a .corrupt-<timestamp>
    Disk-->>Quarantined: Archivo movido a cuarentena (evidencia preservada)
    Svc-->>Test: Retorna AppUserSettingsEntity.defaultSettings con advertencia logged
```

---

## 4. Precondiciones, Flujo Principal y Postcondiciones

- **Precondiciones:**
  - Entorno Dart/Flutter configurado con `Directory.systemTemp` operativo.
  - Dependencias mock y servicios inyectados correctamente.
- **Flujo Principal:**
  1. Se inicializan directorios temporales aislados con limpieza automática (`addTearDown`).
  2. Se ejecutan pruebas de persistencia JSON atómica, aislamiento de symlinks maliciosos, guardado de stems/tomas WAV y transcodificación (éxito, timeout, fallo).
  3. Se ejecutan pruebas de widgets (`testWidgets`) verificando cambios reactivos de estado en ViewModels (toggles, sliders de ADSR, calibrador de frecuencia A4).
- **Postcondiciones:**
  - Cobertura de E/S crítica $\ge 80\%$.
  - Cero advertencias de linter (`flutter analyze --no-pub`).
  - Todas las pruebas pasando exitosamente.
