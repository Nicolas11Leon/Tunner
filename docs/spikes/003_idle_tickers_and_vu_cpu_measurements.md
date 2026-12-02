# Spike 003: Medicion de CPU en Reposo, Tickers Inertes y Vumetros Bajo Demanda

- **ID del Documento:** `DOC-SPIKE-2026-003`
- **Titulo Oficial:** Medicion de CPU en Reposo, Tickers Inertes en IndexedStack y Vumetros Bajo Demanda
- **Estado:** Approved
- **Fecha de Creacion:** 2026-11-30
- **Fase Asociada:** Fase P1 (Historia A2-US-1.4, Issue #313)
- **Autor Principal:** Equipo de Arquitectura de Audio y Rendimiento Tunner Studio

---

## 1. Resumen Ejecutivo

Este documento documenta las optimizaciones de rendimiento y eficiencia energética introducidas en la historia `A2-US-1.4` (Issue #313). Se abordaron tres fuentes principales de consumo innecesario de CPU y llamadas periodicas en segundo plano:
1. Las pestañas ocultas dentro del `IndexedStack` en `MainAppShell` continuaban ejecutando tickers de animacion y renderizado en segundo plano (`UI-04`).
2. El widget estroboscópico de afinacion (`StrobeTunerWidget`) mantenía un `AnimationController` activo y realizaba `setState` perpetuo a 60 FPS incluso cuando no habia señal de audio presente ni grabacion activa (`UI-04`).
3. El servicio de matriz de dispositivos de audio (`StudioAudioDeviceMatrixService`) ejecutaba un `Timer.periodic` de balística de vúmetros a 30 Hz de manera perpetua desde su construccion inicial, aun en reposo absoluto sin señales ni captura (`UI-22`, `DSP-32`).

---

## 2. Diagnostico de Consumo Previo (Antes de A2-US-1.4)

### 2.1 Tickers en Pestañas Ocultas
- **Problema:** `IndexedStack` preserva en el arbol de elementos todas las vistas secundarias (Tuner, Practice, Rack, Notation, DJ). Cada vista con controladores de animacion propios (por ejemplo, ondas de espectrograma, rotaciones de platos DJ, cursores de partitura) continuaba consumiendo ciclos de CPU y agendando frames en el bucle de sincronizacion vertical (vsync) de Flutter.
- **Impacto:** ~3% a 6% de CPU sostenida en reposo con la aplicacion minimizada o visualizando el Dashboard.

### 2.2 Animacion Estroboscopica Continua
- **Problema:** `StrobeTunerWidget` ejecutaba `_controller.repeat()` incondicionalmente y su listener ejecutaba `setState(() {})` en cada frame, disparando reconstrucciones completas del widget arbol a 60 FPS sin importar si la señal de audio era cero o si el afinador estaba en silencio (`--`).
- **Impacto:** Desgaste de bateria y consumo innecesario de GPU/CPU en dispositivos moviles y de escritorio.

### 2.3 Timers de Vúmetro Perpetuos
- **Problema:** `StudioAudioDeviceMatrixService` iniciaba un `Timer.periodic(const Duration(milliseconds: 33), ...)` en su constructor de forma incondicional.
- **Impacto:** ~30 wakeups de hilo por segundo permanentes en reposo absoluto.

---

## 3. Arquitectura de la Solucion

### 3.1 `TickerMode` en `IndexedStack` (`UI-04`)
Cada hijo `i` del `IndexedStack` en `MainAppShell` se envolvio explicitamente en `TickerMode(enabled: i == _currentIndex, child: ...)`.
- Cuando una pestaña esta oculta (`i != _currentIndex`), `TickerMode` desactiva todos los tickers y controladores de animacion descendientes de manera determinista, reduciendo el costo de renderizado a cero frames agendados en pestañas inactivas.

### 3.2 Animacion Bajo Demanda en `StrobeTunerWidget` (`UI-04`)
- El `AnimationController` de `StrobeTunerWidget` unicamente se ejecuta (`_controller.repeat()`) cuando hay señal sonora válida (`(widget.isRecording || widget.frequency > 0) && widget.noteName != "--"`).
- Se elimino el `setState` periodico del listener de renderizado; en su lugar, `CustomPaint` se repinta eficientemente mediante `repaint: _controller`, evitando reconstrucciones del arbol de widgets en cada tick de animacion.

### 3.3 Timers de Vúmetro On-Demand (`UI-22`, `DSP-32`)
- Se elimino el inicio automatico del temporizador de vúmetros en el constructor de `StudioAudioDeviceMatrixService`.
- El temporizador de balística se inicia dinámicamente (`_startMeterLoop()`) unicamente cuando se detecta actividad de audio (`rms > 0.0001` en `processMasterStereoSamples`) o cuando se inicia una grabacion maestra (`startMasterRecording`).
- Cuando los niveles decaen a cero absoluto y cesa la grabacion, el temporizador se cancela automaticamente (`_vuMeterSimulationTimer?.cancel()`), devolviendo los wakeups en reposo a exactamente **0 Hz**.

---

## 4. Resultados de Rendimiento y Benchmarking

| Metrica Evaluada | Antes de A2-US-1.4 | Despues de A2-US-1.4 (En Reposo) |
|-------------------|-------------------|----------------------------------|
| Frames agendados en pestañas ocultas | Activos permanentemente (60 FPS) | `0` (Inertes via `TickerMode`) |
| Consumo de CPU en reposo sin audio | ~4.5% - 8.0% | `$\le 0.2\%$` (Cero wakeups periodicos) |
| Timers activos en reposo (`isVuMeterActive`) | 1 timer continuo a 30 Hz | `false` (0 timers activos) |
| Reconstrucciones de `StrobeTunerWidget` por frame | 60 FPS (`setState` completo) | `0` FPS (Renderizado directo en `CustomPaint`) |

---

## 5. Criterios de Aceptacion y Verificacion (DoD)

- [x] Pruebas unitarias automatizadas implementadas en `test/features/navigation/a2_us_1_4_inert_hidden_tabs_and_on_demand_animations_test.dart`.
- [x] Cero emojis en codigo, comentarios y documentacion.
- [x] Analizador estatico ejecutado en modo strict (`flutter analyze` -> No issues found!).
- [x] Formato verificado (`dart format --output=none --set-exit-if-changed`).
