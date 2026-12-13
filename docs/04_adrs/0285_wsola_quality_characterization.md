# ADR 0285: Caracterizar la calidad WSOLA antes de cambiar el algoritmo

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-13`
- **Fase Asociada:** `Fase 4`
- **Relacionado con:** `DSP-07` (`#651`), [ADR 0241](0241_audio_graph_effects_and_dj_dsp.md), [UC-226](../02_use_cases/226_uc_effects_and_dj_audio_graph.md)

## Contexto

WSOLA ya existe en C11 y se conserva por pista. La prueba disponible medía un seno mono a 1.25x y 0.80x. Una prueba con L=440 Hz/R=660 Hz a 1.15x midió 696.83 Hz en el canal derecho frente a 660 Hz de referencia porque la búsqueda de coincidencia solo leía L.

La prueba exploratoria también reproduce pérdida de un impulso a 2.0x. La literatura describe limitaciones del WSOLA estándar para transientes musicales y técnicas específicas de detección/manejo; preservar transientes requiere una decisión algorítmica separada de la métrica de similitud estéreo.

## Decisión

Caracterizar el procesador con entradas deterministas, ratios extremos y métricas diferenciadas. Mantener WSOLA persistente. Ante el error estéreo reproducible, guardar referencias L/R y puntuar candidatos con correlación normalizada conjunta de ambos canales, sin asignación, lock ni espera activa. No introducir otro algoritmo ni dependencia sin evidencia comparativa.

## Consecuencias

- Las decisiones acústicas quedan ligadas a resultados reproducibles y a tolerancias documentadas.
- Los benchmarks reportan entorno y tiempo de callback, evitando extrapolar porcentajes de CPU entre máquinas.
- Puede revelarse que algunos límites requieren una solución distinta; en ese caso se propone un ADR posterior con comparativa medible.
- La búsqueda de candidatos ahora carga dos canales, elevando el coste aritmético de correlación; medir bajo carga de varias pistas y comparar con el presupuesto del callback.
- La gestión de transientes permanece como trabajo pendiente con evidencia; requiere detección/mapeo temporal y métricas musicales adicionales.
