# PLAN-AUD-03-CI · Estabilización de prueba de descarte de backlog

Global · En progreso · 2026-12-11 · Codex · PR #841

## 1. Alcance y objetivo

Hacer reproducible en CI el caso de prueba del descarte de frames vencidos en `PitchDetectorService`. El test usa un presupuesto de antigüedad de un microsegundo, que permite verificar la condición de descarte sin depender de que el runner tarde varios milisegundos en procesar una ráfaga.

Incluye únicamente el ajuste del umbral configurado en el test, la explicación de la precondición temporal y esta documentación. No cambia la API ni el comportamiento de producción.

## 2. Dependencias y riesgos

- Dart y Flutter: versiones fijadas por el proyecto y su workflow de CI.
- No se agregan dependencias ni se modifica el procesamiento DSP.
- Riesgo: el reloj monotónico del productor debe avanzar entre frames; la aserción ya valida ese contrato de descarte.

## 3. Ejecución

1. Configurar el test de ráfaga con `Duration(microseconds: 1)` y un frame en vuelo.
2. Mantener la comprobación de que se descartan frames y que una cadencia fresca se procesa.
3. Ejecutar el test dirigido y relanzar el workflow fallido de #841.

## 4. Reversión

Revertir el cambio del test y este documento. No hay cambio de producción que revertir.

## 5. Criterios de aceptación

- El test dirigido pasa localmente.
- El shard fallido de CI pasa en el nuevo intento.
- `git diff --check` no reporta errores.
