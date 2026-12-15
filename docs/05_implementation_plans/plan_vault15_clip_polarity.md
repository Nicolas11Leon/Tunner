# PLAN-GLOBAL-VAULT-2026-15 — Polaridad de clips

- Estado: En Progreso
- ADR: N/A
- Documento base: [Especificación](../03_technical_specifications/vault15_clip_polarity.md)

## 1. Alcance
Editar ganancia y polaridad de cada clip en el proyecto y la mezcla.

## 2. Dependencias
Se reutilizan Flutter y el mezclador existente.

## 3. Ejecución
1. Añadir polaridad a la entidad y serialización.
2. Aplicar ganancia y signo en el mezclador y caché.
3. Exponer controles en el menú del clip.
4. Validar mezcla, compatibilidad y análisis.

## 4. Rollback
Revertir el cambio de entidad, mezclador y UI. Base: 873221dc.

## 5. Aceptación
Pruebas de mezcla y persistencia correctas; análisis sin incidencias.
