# Plan de aislamiento y zoom de la línea de tiempo

- ID: PLAN-GLOBAL-VAULT-2026-01
- Fase: Fase 4
- Estado: En Progreso
- ADR: N/A; se conserva la arquitectura de presentación.
- Documento funcional: ../03_technical_specifications/vault01_timeline_repaint.md

## 1. Alcance
Separar superficies de pintura y añadir controles de altura de pista. Conservar el comportamiento temporal y la infraestructura.

## 2. Dependencias
Se usan Flutter y Dart del proyecto. No se añaden paquetes ni enlaces nativos. El coste de las capas de composición debe observarse en dispositivos.

## 3. Ejecución
1. Dominio e infraestructura: conservar contratos existentes.
2. Presentación: aislar pintores y limitar el ajuste de altura.
3. Validación: ejecutar análisis, pruebas de la vista y controles de arquitectura y CI.

## 4. Rollback
Revertir el commit de esta entrega sobre su base de qa si aparecen regresiones visuales.

## 5. Aceptación
Regiones independientes, zoom limitado, pruebas y checks en verde; revisión del mantenedor mediante la PR.
