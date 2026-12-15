# Plan de composición en pantallas bajas

- ID: PLAN-F3-COMPOSITION-2026-VIEWPORT
- Fase: 3
- Estado: En progreso
- ADR: N/A
- Documento funcional: [Especificación](../03_technical_specifications/composition_viewport.md)

## 1. Objetivo y alcance
Evitar desbordamientos verticales al abrir composición en ventanas bajas. Incluye distribución de controles y lienzo. Excluye cambios de edición musical.

## 2. Dependencias
Flutter existente; sin dependencias nuevas ni cambios de audio.

## 3. Ejecución
- Dominio e infraestructura: sin cambios.
- Presentación: limitar y permitir desplazamiento de controles conservando el lienzo.
- Validación: pruebas de composición, flujo unificado y análisis estático.

## 4. Rollback
Revertir el commit de distribución sobre a81f843c.

## 5. Criterios de aceptación
Sin overflow en ventanas bajas; controles accesibles y lienzo visible; pruebas y CI verdes.
