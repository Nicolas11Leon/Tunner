# Plan de implementación QA-22: extracción del sintetizador de stems

## Metadatos

- **ID del plan:** PLAN-GLOBAL-QA22-2026
- **Título:** Modularización compatible del sintetizador offline de stems
- **Fase del proyecto:** Global
- **Estado:** En ejecución
- **ADR relacionado:** [ADR-0295](../04_adrs/0295_stem_synthesizer_part_mixins.md)
- **Documento funcional base:** [DOC-AUDIO-2026-22](../03_technical_specifications/qa22_stem_synthesizer_modular_specification.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Reducir `stem_audio_synthesizer.dart` a una fachada de menos de 700 LOC y distribuir operaciones en mixins de biblioteca que preserven el API y la salida PCM.

### 1.2 Límites

**Incluido:** cálculo temporal, síntesis fallback de melodía/metrónomo/acompañamiento/pistas, codec WAV y dos rutas de exportación; catálogo documentado de parámetros fallback; regresiones.

**Excluido:** cambios de fórmula, tono, paneo, normalización, dither, formato WAV/MIDI, SoundFont, renderer de partituras y capas de presentación.

## 2. Dependencias y riesgos

- Sin dependencias nuevas. Dart/Flutter y packages fijados por el repo.
- Sin FFI o cambios de hilos.
- Riesgo de API: extraer métodos a mixins debe mantener firmas y acceso público en la clase compuesta.
- Riesgo acústico: cualquier cambio de redondeo o evaluación de amplitud puede alterar PCM; la prueba de referencia lo detecta.

## 3. Ejecución

1. [x] Leer AGENTS.md y las dos plantillas; inventariar miembros y consumidores.
2. [x] Definir ADR y documentación técnica antes de modificar código fuente.
3. [x] Reducir la fachada y extraer partes de temporización, síntesis, WAV y exportación.
4. [x] Añadir constantes documentadas para perfiles tímbricos fallback; conservar exactamente las operaciones.
5. [x] Añadir regresión de muestras PCM de referencia y ejecutar pruebas de sintetizador/exportación.
6. [ ] Ejecutar analyze, formato, límite LOC y CI completo hacia `qa`.

## 4. Rollback

Revertir el commit del PR. No hay migración ni cambios persistidos; la salida vuelve a la implementación monolítica.

## 5. Criterios de aceptación

- La fachada sigue siendo `const` y mantiene los nombres/tipos de los miembros públicos.
- Ninguna fuente Dart modificada supera 700 LOC.
- Longitud, samples seleccionados y pico del PCM fallback coinciden con baseline.
- Pruebas focalizadas y pipeline completo en verde.
- Documentos/ADR actualizados.
