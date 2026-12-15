# PLAN-GLOBAL-QA-2026-05 — Análisis estático estricto

- Fase: Global
- Estado: En Progreso
- ADR: N/A
- Documento base: [Especificación](../03_technical_specifications/qa05_strict_analysis.md)

## 1. Alcance
Ampliar reglas de asincronía y recursos y exigir análisis sin incidencias en CI. Se conserva el comportamiento del producto.

## 2. Dependencias
Se utilizan Flutter y Dart existentes; no se añaden paquetes.

## 3. Ejecución
1. Activar reglas y revisar diagnósticos.
2. Corregir incidencias de código.
3. Configurar CI para fallar ante advertencias e incidencias informativas.
4. Ejecutar análisis y pruebas de regresión.

## 4. Rollback
Revertir el commit de configuración y las correcciones asociadas. Base: fb7ee354.

## 5. Aceptación
Análisis sin incidencias, CI estricto y regresiones en verde.
