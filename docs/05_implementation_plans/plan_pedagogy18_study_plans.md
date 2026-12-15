# Plan de implementación
- ID: PLAN-FASE3-PEDAGOGY-2026-18
- Fase: Fase 3
- Estado: En Progreso
- ADR: [0348](../04_adrs/0348_study_plan_exchange.md)
- Documento: [Especificación](../01_product_vision/doc_pedagogy18_study_plans.md)

## 1. Alcance
Intercambiar planes completos de lecciones guiadas y guardar las importaciones en el dispositivo. La edición avanzada de planes queda fuera del alcance.

## 2. Dependencias
Dart, Flutter y el puerto de archivos existentes; sin dependencias nuevas.

## 3. Ejecución
1. Definir esquema versionado y validar límites en dominio.
2. Guardar y recuperar planes a través del puerto local.
3. Añadir importación y exportación al catálogo de lecciones.
4. Verificar análisis, pruebas y límites de fuentes.

## 4. Rollback
Revertir el commit del PR. Los archivos JSON exportados siguen siendo independientes.

## 5. Aceptación
- [ ] Ida y vuelta y rechazo de entradas inválidas.
- [ ] Plan importado disponible tras recargar.
- [ ] CI de QA en verde.
