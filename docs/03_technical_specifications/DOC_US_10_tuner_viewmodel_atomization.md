# Especificación Técnica: Atomización de TunerViewModel (US-10)

---

## Metadatos del Documento

- **ID del Documento:** `DOC-TUNER-2026-010`
- **Título Oficial:** `Atomización de TunerViewModel en Controladores Cohesivos <= 700 LOC`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-03`
- **Última Modificación:** `2026-12-03`
- **Fase Asociada:** `S1 (US-10 / #277)`
- **Autor / Revisor Principal:** `Equipo de Arquitectura Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación define la descomposición estructural de `TunerViewModel` (`lib/features/tuner/presentation/tuner_viewmodel.dart`, originalmente de 3,931 LOC) en una fachada ligera (`<= 700` LOC) respaldada por un contexto compartido (`TunerVmContext`) y controladores cohesivos por dominio funcional bajo `lib/features/tuner/presentation/controllers/`, cada uno estrictamente acotado a `<= 700` LOC. El objetivo es eliminar la deuda de mantenibilidad y acoplamiento manteniendo intacta al 100% la API pública consumida por la interfaz, los puertos de sesión y las pruebas automatizadas.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
El archivo `tuner_viewmodel.dart` concentraba captura de audio DSP, detección de tono y acordes, calibración de micrófono y perfiles de instrumento, metrónomo y evaluación práctica, gestión de partituras y biblioteca, y preferencias/persistencia en una sola clase de 3,931 líneas. Esta concentración dificultaba la lectura, aumentaba el riesgo de regresiones y bloqueaba la compuerta de tamaño de archivo (`<= 700` LOC).

### 2.2 Fundamento Teórico / Físico / Musical
La descomposición preserva intactas las constantes DSP, fórmulas de desviación en cents ($\text{cents} = 1200 \cdot \log_2(f / f_{\text{ref}})$), cálculo de temperamentos históricos (`TemperamentEngine`), filtrado acústico de instrumentos y temporización del metrónomo sin introducir latencia ni copias adicionales en el hilo de UI.

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** `tuner_viewmodel.dart` y cada archivo en `lib/features/tuner/presentation/controllers/` deben tener `<= 700` LOC.
- **REQ-02:** Cero directivas `part` o `part of` en todo `lib/`.
- **REQ-03:** El grafo de dependencias entre `tuner_viewmodel.dart`, `controllers/*.dart` y `tuner_vm_context.dart` debe formar un DAG acíclico sin ciclos Tarjan (`ARCH-02`).
- **REQ-04:** La API pública de `TunerViewModel` (constructores, puertos ISP, getters, setters, métodos, `notifyListeners()`, `dispose()`) permanece 100% compatible.

### 3.2 Casos de Borde y Condiciones de Error
- **Errores de captura de audio:** El manejador `onCaptureError` en `TunerAudioDspController` debe respetar `_ctx.isDisposed` antes de actualizar telemetría o notificar listeners.
- **Ciclo de vida (`dispose`):** Todos los `Timer`, `StreamSubscription` y controladores externos (`PracticeRecorderController`, `ScoreEditorController`, `VocalPedagogyController`, `ScorePlaybackCoordinator`, `AcousticTelemetryBus`, `PolyphonicVoicePool`) deben liberarse determinísticamente en `dispose()`.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
No se modifica la capa de dominio. Todos los controladores consumen exclusivamente contratos e interfaces de dominio (`IPitchDetectorService`, `IMetronomeService`, `IScoreParserService`, `IAudioSynthesizerService`, etc.).

### 4.2 Capa de Infraestructura / Datos (Data Layer)
No se modifica la capa de infraestructura. Cero imports directos de `infrastructure` o `data` desde `presentation` (`ARCH-04`).

### 4.3 Capa de Presentación (Presentation Layer)
- `lib/features/tuner/presentation/tuner_viewmodel.dart`: Fachada pública (`ChangeNotifier` + puertos ISP) que delega a los controladores.
- `lib/features/tuner/presentation/controllers/tuner_vm_context.dart`: Estado compartido, dependencias y callbacks desacoplados.
- `lib/features/tuner/presentation/controllers/tuner_audio_dsp_controller.dart`: Listeners de captura, ingesta bus/DSP, tono, acordes, temperamentos y telemetría.
- `lib/features/tuner/presentation/controllers/tuner_calibration_instrument_controller.dart`: Calibración de micrófono, perfiles de instrumento, rigor acústico, diapasón, dron, SF2 y consola mezcladora.
- `lib/features/tuner/presentation/controllers/tuner_metronome_practice_controller.dart`: Metrónomo, transporte de partitura, tap tempo, evaluación de práctica, Smart Wait, auto-record, rampa BPM y calentamiento.
- `lib/features/tuner/presentation/controllers/tuner_score_workspace_controller.dart`: Biblioteca, workspace de partituras, importación/exportación `.tunner` y delegación a `ScoreEditorController` / `VocalPedagogyController`.
- `lib/features/tuner/presentation/controllers/tuner_preferences_persistence_controller.dart`: Tema, paletas, modo de visualización, configuración de workspace y persistencia local.
- `lib/features/tuner/presentation/controllers/tuner_calibration_and_drone_helper.dart`: Helper puro existente de calibración y dron.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** Sin impacto en el pipeline de audio/telemetría ($\le 10\text{ ms}$); delegación directa en memoria sin copias ni async extra.
- **Consumo de Memoria:** Determinista; única instancia de `TunerVmContext` por `TunerViewModel`.

---

## 6. Plan de Pruebas y Validación (QA)

- [x] Pruebas de arquitectura (`test/core/architecture/`): cero ciclos Tarjan, cero violaciones `ARCH-03`/`ARCH-04`.
- [x] Prueba de descomposición (`test/features/tuner/arch_2_viewmodel_decomposition_test.dart`): cero `part`/`part of` y telemetría atómica.
- [x] Prueba dedicada US-10 (`test/features/tuner/us_10_tuner_viewmodel_atomization_test.dart`): verificación de límite `<= 700` LOC en `tuner_viewmodel.dart` y todos los controladores, cero `part`/`part of` y comportamiento funcional intacto.
- [x] Suites completas `test/features/tuner/`, `test/features/navigation/`, `test/mcp/` y `flutter analyze --no-pub`.

---

## 7. Referencias Técnicas y Bibliografía

1. *ADR-0269: Atomización de God Classes Restantes (ARCH-10).*
2. *ADR-0275: Atomización de TunerViewModel en Controladores Cohesivos (US-10).*
3. *UC-260: Atomización de TunerViewModel en Controladores Cohesivos.*
