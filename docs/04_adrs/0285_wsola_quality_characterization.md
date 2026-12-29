# ADR 0285: Caracterizar la calidad WSOLA antes de cambiar el algoritmo

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-13`
- **Fase Asociada:** `Fase 4`
- **Relacionado con:** `DSP-07` (`#651`), [ADR 0241](0241_audio_graph_effects_and_dj_dsp.md), [UC-226](../02_use_cases/226_uc_effects_and_dj_audio_graph.md)
- **Completado por el ADR 0365:** [tempo, tono y efectos en los platos DJ](0365_tempo_tono_y_efectos_en_los_platos_dj.md)

## Contexto

WSOLA ya existe en C11 y se conserva por pista. La prueba disponible medía un seno mono a 1.25x y 0.80x. Una prueba con L=440 Hz/R=660 Hz a 1.15x midió 696.83 Hz en el canal derecho frente a 660 Hz de referencia porque la búsqueda de coincidencia solo leía L. La prueba de impulsos a 2.0x también perdía el ataque de frame 6000.

La literatura describe limitaciones del WSOLA estándar en transientes musicales y propone detección/manejo específico. Por ello se decidió añadir un detector de ataques de coste acotado y anclar la ventana candidata al instante nominal de salida, manteniendo el lookahead y tolerancia existentes.

## Decisión

Caracterizar el procesador con entradas deterministas, ratios extremos y métricas diferenciadas. Mantener WSOLA persistente. Puntuar candidatos con correlación normalizada conjunta L/R. Para ataques, medir energía de derivada estéreo; si el pico/RMS supera 6, resolver una posición candidata que lleve el ataque a `t/r`, limitada por la tolerancia de ±256 muestras. Ambas rutas evitan asignación, lock y espera activa. No introducir otro algoritmo ni dependencia sin evidencia comparativa.

## Consecuencias

- Las decisiones acústicas quedan ligadas a resultados reproducibles y a tolerancias documentadas.
- Los benchmarks reportan entorno y tiempo de callback, evitando extrapolar porcentajes de CPU entre máquinas.
- Puede revelarse que algunos límites requieren una solución distinta; en ese caso se propone un ADR posterior con comparativa medible.
- La búsqueda de candidatos ahora carga dos canales, elevando el coste aritmético de correlación; medir bajo carga de varias pistas y comparar con el presupuesto del callback.
- El detector agrega una pasada lineal y unas pocas operaciones escalares por ventana; el benchmark de `render_block_planar` mide el coste agregado del grafo para 1/4/8 pistas.
- El detector usa un umbral verificable con tonos y ataques sintéticos; los resultados no sustituyen escucha subjetiva ni corpus de grabaciones reales.


## Organización de módulos

La implementación de WSOLA reside en `native/engine/tunner_wsola.c`, separada del resto de procesadores de `tunner_dj_fx.c`. El módulo privado `tunner_dj_fx_internal.h` comparte utilidades escalares entre unidades C. CMake y `hook/build.dart` compilan todos los módulos. Esta separación mantiene cada fuente modificada bajo el límite de 700 líneas aplicado por CI y facilita revisar DSP por responsabilidad sin cambiar la API FFI.
