# PLAN-TUNER-02-CI · Espera determinista del resultado de acorde

Global · En progreso · 2026-12-11 · Codex · PR #854

## 1. Alcance y objetivos

Corregir el test de regresión de C mayor para esperar el resultado correcto del análisis DSP. La espera anterior terminaba ante cualquier acorde reconocido, incluso una triada provisional obtenida de una ventana parcial.

El cambio se limita a la condición de espera del test y a su documentación. No altera el filtro de banda ni el detector de producción.

## 2. Dependencias y tecnologías

Se usan Flutter y Dart fijados por el proyecto. No se agregan paquetes, dependencias nativas ni cambios de arquitectura.

## 3. Ejecución

1. Hacer que el test espere simultáneamente símbolo C y calidad mayor.
2. Ejecutar el corpus acústico de acordes.
3. Relanzar el job de CI que ejecutó el test.

## 4. Reversión

Revertir la condición de espera y este documento; no hay cambios productivos.

## 5. Criterios de aceptación

- El corpus de verdad acústica pasa en local.
- El shard que falló pasa en el nuevo workflow.
- `git diff --check` queda limpio.
