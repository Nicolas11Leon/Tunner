# Plan de implementación
- ID: PLAN-FASE3-PEDAGOGY-2026-08
- Fase: Fase 3
- Estado: En Progreso
- ADR: [0351](../04_adrs/0351_practice_achievements.md)
- Documento: [Especificación](../01_product_vision/doc_pedagogy08_achievements.md)

## 1. Alcance
Rachas diarias, metas semanales en sesiones y logros locales.
## 2. Dependencias
Dart y Flutter existentes, puerto de archivos local.
## 3. Ejecución
1. Definir reglas y agregación de fechas.
2. Persistir sesiones y meta local.
3. Mostrar progreso y permitir ajustar la meta.
4. Verificar análisis, pruebas y CI.
## 4. Rollback
Revertir el PR. Los datos del historial de práctica se conservan.
## 5. Aceptación
Pruebas de calendario, almacenamiento e interfaz correctas y CI verde.
