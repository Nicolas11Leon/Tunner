# Plan NOTATION-15: validación de compases

- **ID:** PLAN-FASE3-NOTATION-2026-715
- **Fase:** Fase 3; **Estado:** En progreso; **ADR:** N/A (sin cambio arquitectónico).
- **Documento funcional:** [Especificación](../03_technical_specifications/notation_15_validacion_compases.md).

## 1. Alcance y objetivos
Detectar intervalos sin cubrir o fuera de límites por voz y pentagrama en el compás seleccionado y permitir rellenar huecos con silencios, con soporte de deshacer. Quedan fuera anacrusas y cambios de métrica dentro del compás.

## 2. Dependencias y tecnología
Se usan Dart y Flutter ya fijados por el proyecto; sin paquetes, FFI ni procesamiento de audio. La operación escala con el número de notas, no con la resolución de ticks.

## 3. Ejecución
1. Dominio: calcular cobertura por voz mediante intervalos y rellenar huecos sin modificar notas.
2. Datos: sin cambios.
3. Presentación: mostrar el diagnóstico seleccionado y ofrecer reparación reversible.
4. QA: pruebas unitarias y de widget pertinentes; ejecutar análisis y regresiones disponibles.

## 4. Rollback
Base: `4ce967ee9e385bec30f0851d17cd65dcb9ed114f`. Revertir el commit de la funcionalidad.

## 5. Aceptación
Diagnóstico correcto para acordes, voces y límites; silencios cubren los huecos; deshacer restaura el estado; análisis y pruebas satisfactorios. La aprobación del mantenedor precede al merge.
