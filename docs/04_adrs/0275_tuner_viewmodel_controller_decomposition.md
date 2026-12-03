# Architecture Decision Record (ADR) 0275: Atomización de TunerViewModel en Controladores Cohesivos (US-10)

- **Estado:** Aprobado
- **Fecha:** 2026-12-03
- **Fase:** S1 (`US-10` / `#277`)
- **Relacionado:** `DOC-TUNER-2026-010`, `PLAN-S1-TUNER-2026-010`, `UC-260`, `ADR-0269`

---

## 1. Contexto y Problema
`lib/features/tuner/presentation/tuner_viewmodel.dart` creció hasta alcanzar 3,931 LOC y más de 220 miembros públicos/privados, concentrando captura DSP, calibración de micrófono, metrónomo/práctica, gestión de partituras/biblioteca, preferencias/persistencia y delegación de sub-controladores en un único archivo monolítico.

Adicionalmente, las compuertas arquitectónicas del repositorio prohíben estrictamente:
- Directivas `part` / `part of` bajo `lib/` (`arch_2_viewmodel_decomposition_test.dart`).
- Ciclos Tarjan (SCC) en el grafo de imports (`ARCH-02`).
- Dependencias `presentation -> infrastructure/data` (`ARCH-04`) o `StudioCompositionRoot` (`ARCH-03`).

## 2. Decisión Arquitectónica
1. **Umbral estricto de `<= 700` LOC:** Tanto `tuner_viewmodel.dart` como cada controlador bajo `lib/features/tuner/presentation/controllers/` deben mantenerse en `<= 700` LOC.
2. **Patrón Contexto Compartido + Controladores por Composición (DAG Acíclico):**
   - Se introduce `TunerVmContext` (`tuner_vm_context.dart`) como contenedor de estado compartido, dependencias inyectadas y callbacks desacoplados (`onNotifyListeners`, `onAutoSave`, `onUpdateTelemetry`, etc.).
   - Se extraen cinco controladores cohesivos en `lib/features/tuner/presentation/controllers/`:
     - `TunerAudioDspController` (`tuner_audio_dsp_controller.dart`)
     - `TunerCalibrationInstrumentController` (`tuner_calibration_instrument_controller.dart`)
     - `TunerMetronomePracticeController` (`tuner_metronome_practice_controller.dart`)
     - `TunerScoreWorkspaceController` (`tuner_score_workspace_controller.dart`)
     - `TunerPreferencesPersistenceController` (`tuner_preferences_persistence_controller.dart`)
   - Se conserva `TunerCalibrationAndDroneHelper` (`tuner_calibration_and_drone_helper.dart`) como helper puro reutilizado por `TunerCalibrationInstrumentController`.
   - Ningún controlador importa `tuner_viewmodel.dart` ni genera ciclos entre controladores (DAG estricto: `TunerViewModel` -> `controllers/*` -> `TunerVmContext`).
3. **Preservación al 100% de la API Pública:** `TunerViewModel` conserva exactamente sus constructores, interfaces (`IGuidedLessonSessionPort`, `IChordAnalyzerSessionPort`, `IScoreEditorSessionPort`), getters, setters, métodos, `notifyListeners()` y `dispose()`, delegando a los controladores y al contexto.

## 3. Consecuencias
- **Positivas:** Eliminación de la God Class `TunerViewModel`, cumplimiento de `<= 700` LOC por archivo, grafo de dependencias acíclico sin `part`/`part of`, y cero regresiones en consumidores UI o pruebas existentes.
- **Negativas:** Mayor número de archivos en `lib/features/tuner/presentation/controllers/` y necesidad de mantener sincronizados los callbacks de `TunerVmContext` ante futuras extensiones.
