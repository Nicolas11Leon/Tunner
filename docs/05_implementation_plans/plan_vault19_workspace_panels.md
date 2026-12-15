# PLAN-GLOBAL-VAULT-2026-19 — Separar panel de activos

- Estado: En Progreso
- ADR: N/A; se conserva la arquitectura de presentación.
- Documento base: [Especificación](../03_technical_specifications/vault19_workspace_panels.md)

## 1. Alcance
Extraer el listado y sus filas del modal manteniendo contratos públicos y la línea temporal.

## 2. Dependencias
Flutter existente, sin cambios de paquetes ni motor de audio.

## 3. Ejecución
1. Extraer panel y filas con entradas explícitas.
2. Mantener el controlador de búsqueda en el modal.
3. Validar interacciones y análisis.

## 4. Rollback
Revertir el commit de extracción; base 8074b117.

## 5. Aceptación
Archivos bajo 700 líneas, filtros y arrastre funcionales, análisis y regresiones en verde.
