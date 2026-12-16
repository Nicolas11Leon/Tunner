# PLAN-GLOBAL-UX-2026-04 — Búsqueda difusa

- Estado: En Progreso
- ADR: N/A
- Documento base: [Especificación](../03_technical_specifications/ux04_fuzzy_command_search.md)

## 1. Alcance
Añadir ranking a la paleta de comandos y conservar sus acciones y filtros.

## 2. Dependencias
Dart y Flutter existentes. Sin paquetes nuevos.

## 3. Ejecución
1. Implementar normalización y ranking puro.
2. Conectar la paleta y conservar navegación.
3. Verificar resultados y pruebas de interfaz.

## 4. Rollback
Revertir el commit de búsqueda. Base: 873221dc.

## 5. Aceptación
Coincidencias exactas, parciales y con errores pequeños pasan las pruebas y el análisis.
