# Plan de implementación QA-15: catálogo DSP documentado

## Metadatos

- **ID:** PLAN-GLOBAL-QA15-2026
- **Fase:** Global
- **Estado:** Completado
- **ADR relacionado:** [ADR-0294](../04_adrs/0294_catalogo_constantes_dsp.md)
- **Documento base:** [DOC-QA-2026-15](../03_technical_specifications/qa15_dsp_constant_catalog.md)

## 1. Alcance

### Objetivo

Centralizar parámetros algorítmicos DSP restantes seleccionados en un catálogo Dart puro, preservando valores efectivos y documentando unidades/derivación.

### Incluido

- Limitador offline, remuestreador, filtros biquad, procesador dinámico, reverb Schroeder, envolvente ADSR, TD-PSOLA, panner binaural, convolución IR y oscilador SF2.
- Pruebas de regresión para constantes recién catalogadas.
- Auditoría de búsqueda para separar parámetros algorítmicos de valores de protocolo, datos musicales y coeficientes matemáticos.

### Excluido

- Cambiar cualquier respuesta/sonoridad DSP.
- Configuración editable por usuario y cambios de UI.
- Reescritura de literales de MIDI/WAV/SF2, notación, unidades o inicializaciones matemáticas.
- Renderizadores de stems y partituras (exceden el límite de 700 LOC y requieren descomposición previa en historias separadas).
- Formatos estandarizados y coeficientes matemáticos explícitos.

## 2. Dependencias y riesgo

- Sin nuevas dependencias ni bindings.
- Riesgo de regresión acústica bajo si se copian exactamente valores y se ejecuta suite focalizada.
- Sin impacto en la ruta de tiempo real; las constantes son estáticas.

## 3. Ejecución

1. [x] Leer constitución y plantillas; inspeccionar fuentes/test relevantes.
2. [x] Redactar catálogo, alcance, plan, caso de uso y ADR antes del código.
3. [x] Añadir catálogo de constantes por algoritmo con documentación.
4. [x] Sustituir únicamente referencias de parámetros identificados, preservando valores.
5. [x] Añadir/actualizar pruebas; ejecutar analyze y suite focalizada.
6. [x] Validar límite LOC, formato y diff; pipeline completo de CI verde.

## 4. Rollback

Revertir el commit de este PR. Al no cambiar valores, no hay migración de datos ni feature flag.

## 5. Criterios de aceptación

- Todas las sustituciones son numéricamente idénticas.
- Cada constante catalogada tiene unidades y justificación verificable.
- Pruebas focalizadas y análisis pasan.
- Ningún archivo fuente modificado supera 700 líneas.
- ADR, especificación y UC quedan enlazados.
