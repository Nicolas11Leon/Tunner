# Technical Specification: Range Guards and .tunner Magic Bytes Dispatcher

- **ID del Documento:** DOC-UI-SEC-2026-0324
- **Título Oficial:** Guardas de fallos alcanzables y apertura de .tunner por magic bytes
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-01
- **Fase Asociada:** Fase 2 / Auditoría A2
- **Autor / Revisor Principal:** Tunner Core Team

## 1. Resumen Ejecutivo
Esta especificación detalla las correcciones y guardas de robustez para prevenir excepciones en tiempo de ejecución, fallos de renderizado, fugas de ciclo de vida en widgets, y validación criptográfica/estructural de archivos `.tunner` mediante magic bytes.

## 2. Contexto del Problema y Justificación
- **UI-17:** Acceso a índices de compases sin verificar si la lista `measures` está vacía.
- **UI-18:** Rangos negativos o división por cero en editores de partituras.
- **UI-14:** Cálculos de fase con valores no finitos (`NaN` / `Infinity`).
- **UI-16:** Invocación de efectos secundarios en `build()`.
- **UI-10:** Manejo incompleto de promesas de persistencia sin `try/catch` ni verificación de `mounted`.
- **SEC-01:** Apertura insegura de contenedores `.tunner` sin verificar magic bytes (`PK\x03\x04` vs `TUNP`).
- **SEC-14:** Ejecución de comandos de benchmark DSP sin límites acotados ni aislamiento de hilo.
- **UI-21:** Paneles laterales sin restricciones de ancho con `Constraints`.

## 3. Especificación Funcional
- **REQ-01:** `tuner_viewmodel.dart` debe verificar `measures.isNotEmpty` y `_currentMeasureIndex` dentro de rango válido antes de indexar.
- **REQ-02:** `score_editor_modal.dart` debe aplicar `max(1, totalTicks - 1)` en divisiones y sliders.
- **REQ-03:** `harmonic_beat_gauge.dart` debe validar `isFinite` y normalizar fases acumuladas.
- **REQ-04:** `.tunner` loader debe inspeccionar los primeros 4 bytes (`PK\x03\x04` o `TUNP`) antes de deserializar, rechazando archivos corruptos con un mensaje claro.
- **REQ-05:** `dsp bench` debe limitar las iteraciones máximas y ejecutarse en `Isolate.run` asegurando `dispose()`.

## 4. Diseño Técnico
- Capa de Dominio / Presentación adaptada con guardas defensivas puras en Dart.
- Verificación binaria de magic bytes basada en `List<int>` en la capa de infraestructura / IO.
