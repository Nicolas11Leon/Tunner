# PLAN-TUNER-02-CI · Espera determinista del resultado de acorde

Global · En progreso · 2026-12-11 · Codex · PR #854

## 1. Alcance y objetivos

Corregir las esperas del test de regresión de acordes entre captura y DSP. La espera de C mayor termina solo ante el resultado esperado; las dos esperas entre isolates permiten hasta 15 s bajo carga del runner, frente al límite anterior de 5 s.

El cambio se limita a la condición de espera del test y a su documentación. No altera el filtro de banda ni el detector de producción.

## 2. Dependencias y tecnologías

Se usan Flutter y Dart fijados por el proyecto. No se agregan paquetes, dependencias nativas ni cambios de arquitectura.

## 3. Ejecución

1. Hacer que el test espere simultáneamente símbolo C y calidad mayor.
2. Dar más tiempo a los dos resultados que cruzan el isolate de DSP.
3. Ejecutar el corpus acústico y el test de integración de chord DSP.
4. Relanzar el workflow del PR.

## 4. Reversión

Revertir la condición de espera y este documento; no hay cambios productivos.

## 5. Criterios de aceptación

- El corpus de verdad acústica pasa en local.
- El shard que falló pasa en el nuevo workflow.
- `git diff --check` queda limpio.
