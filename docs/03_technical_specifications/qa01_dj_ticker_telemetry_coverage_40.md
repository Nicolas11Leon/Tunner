# DOC-QA01-2026-040: Cobertura de ticker y telemetría DJ

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-040`
- **Título Oficial:** Cobertura del controlador de ticker y telemetría DJ
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor del proyecto

## 1. Resumen Ejecutivo

Esta tranche agrega pruebas directas a `DjVmTickerTelemetryController`, responsable de avanzar decks y automix con un timer periódico, capturar audio mezclado y publicar medidores VU y fase de beat. El LCOV oficial del PR #1040 cubre 37/99 líneas de este controlador; no se encontró una suite que lo instancie directamente.

Las pruebas aislarán reloj, decks, grabación y visibilidad de telemetría usando las dependencias en memoria disponibles. No se modifica la ruta productiva de audio ni se requieren dispositivos físicos.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

La cobertura existente no verifica el avance temporal de los decks, el silenciamiento del snapshot cuando la UI está oculta o el dispositivo está dispuesto, ni el envío de cortes de audio al recorder cuando la captura está activa.

### 2.2 Fundamento Teórico / Físico / Musical

La fase de beat se calcula como la fracción del periodo transcurrido: `phase = (posición_ms mod beat_ms) / beat_ms`, con `beat_ms = 60000 / BPM`. No se añaden constantes DSP; el intervalo del ticker de 33 ms ya forma parte del comportamiento vigente y equivale aproximadamente a 30 Hz.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** La fase de beat queda dentro de `[0, 1)` y respeta el BPM efectivo acotado por el deck.
- **REQ-02:** Los snapshots actualizan VU y fase solo si el controlador sigue activo y la telemetría de UI está visible.
- **REQ-03:** Cada tick avanza decks activos y publica cambios solo cuando hay trabajo.
- **REQ-04:** Con grabación activa, el tick mezcla las rebanadas de audio disponibles y agrega un bloque al recorder.
- **REQ-05:** Cargar preferencias después de disponer el contexto no muta ni notifica estado.

### 3.2 Casos de Borde y Condiciones de Error

- Deck inactivo, deck A/B en reproducción y automix activo.
- Telemetría oculta, controlador dispuesto o deck con BPM extremo.
- Grabación con buffers disponibles, buffers vacíos y modo demo habilitado/deshabilitado.
- Inicialización de persistencia antes y después de `dispose`.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se reutilizan `DjDeckEntity`, `DjPerformanceOrchestrator`, `DjLiveMixRecorderEntity` y `DjVmContext`; no se cambian contratos.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Los casos usan player y sintetizador en memoria. El tiempo se controla con el mecanismo de reloj de tests existente, sin sleeps reales ni acceso a hardware.

### 4.3 Capa de Presentación (Presentation Layer)

Se observan `ValueNotifier` de telemetría, posiciones/ángulos de decks, estado del grabador y notificaciones del contexto.

## 5. Criterios de Rendimiento y Benchmarking

- Sin cambios de producción ni trabajo de audio fuera del timer de 30 Hz ya existente.
- Suite bajo 700 LOC y sin esperas activas.

## 6. Plan de Pruebas y Validación (QA)

- [x] Cubrir fase, visibilidad/disposición, inicialización de persistencia y transiciones del ticker.
- [x] Cubrir grabación con buffers de audio en memoria.
- [x] Suite focal: 6/6; LCOV aislado: 72/99 (no representa el delta consolidado); analyzer, formato y `git diff --check` limpios; 112 LOC.
- [ ] Revisar CI, secret scan y LCOV oficiales antes de integrar en `qa`.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/dj_console/presentation/controllers/dj_vm_ticker_telemetry_controller.dart`
2. `lib/features/dj_console/presentation/controllers/dj_vm_context.dart`
3. LCOV oficial del PR #1040: controlador `dj_vm_ticker_telemetry_controller.dart` 37/99; combinado `core/` + `features/` 74.105/82.886 (89,4059%).
