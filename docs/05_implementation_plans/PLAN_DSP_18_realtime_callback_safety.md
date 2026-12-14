# PLAN-DSP-18-2026-001: Verificación de seguridad del callback C11

- **Título de la Implementación:** Medir asignaciones y bloqueos en el callback real de audio
- **Fase del Proyecto:** Fase 2
- **Estado:** Validado por CI; pendiente revisión y merge
- **ADR Relacionado:** [ADR-0311](../04_adrs/0311_dsp18_realtime_callback_audit.md)
- **Documento Funcional Base:** [DOC-DSP-18-2026-001](../03_technical_specifications/DOC_DSP_18_realtime_callback_safety.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Ampliar el verificador nativo para invocar el callback de miniaudio directamente y detectar `malloc`, `calloc`, `realloc`, `free` y bloqueos mutex en rutas de tono, callback pull y síntesis SF2 precargada.

### 1.2 Límites del Alcance

- **Incluido:** `realtime_probe.c`, `check_realtime.sh` y evidencia técnica de DSP-18.
- **Excluido:** cambiar el procesamiento audible, la API FFI o el modelo de concurrencia de producción.

## 2. Análisis de Dependencias y Tecnologías

- C11, GCC/Clang y `--wrap` de GNU ld existentes en CI Linux.
- No agrega dependencias; la prueba usa el SoundFont ya versionado.
- El probe invoca código de render bajo medición en el hilo de prueba; no accede a hardware real.

## 3. Plan Paso a Paso

1. Redactar especificación, caso de uso y ADR antes de modificar fuentes.
2. Extender el probe para llamar `_tunner_ma_duplex_callback` con buffers preasignados.
3. Medir tono, captura, callback pull, clip PCM y SF2 antes/durante el callback.
4. Correr `check_realtime.sh`, formato, análisis y pruebas relevantes. **Completado:** probe nativo y regresiones de audio locales pasan; `flutter analyze --no-pub` no reporta issues.
5. Revisar el job CI de tiempo real y guardar el resultado en el PR. **Completado:** run 1108 (`49169442163`) y secret scan (`49169442141`) terminaron en verde; el job nativo verificó allocations, locks y alineación ABI.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `origin/qa` (`ee741382`).
- **Mitigación Inmediata:** revertir cambios del probe y conservar el callback de producción sin cambios.

## 5. Criterios de Aceptación

- [x] El callback real completa cada escenario sin llamadas a asignación/liberación ni mutex.
- [x] El test cubre render intercalado/planar, captura, callback pull, SF2 y clip PCM.
- [x] `check_realtime.sh`, `flutter analyze --no-pub` y regresiones de audio pasan.
- [x] El PR independiente a `qa` describe y enlaza la evidencia para el follow-up DSP-18-FU (#911); el alcance base DSP-18 (#664) ya se completó mediante #846.
