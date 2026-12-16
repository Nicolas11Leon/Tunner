# Plan de implementación
- ID: PLAN-FASE3-PEDAGOGY-2026-11
- Título: Feedback visual de tiempo
- Fase: Fase 3
- Estado: En Progreso
- ADR: [0349](../04_adrs/0349_timing_feedback.md)
- Documento: [Especificación](../01_product_vision/doc_pedagogy11_timing.md)

## 1. Alcance
Calcular y mostrar desviaciones durante práctica guiada. La calibración física de latencia queda fuera del alcance.

## 2. Dependencias
Dart y Flutter existentes; sin dependencias nuevas.

## 3. Ejecución
1. Implementar evaluación pura de ataques.
2. Conectar eventos de altura y reloj de práctica.
3. Dibujar aviso breve en el overlay.
4. Ejecutar análisis y pruebas.

## 4. Rollback
Revertir el commit para recuperar el comportamiento anterior.

## 5. Aceptación
Pruebas de límites y reinicio, análisis limpio y CI verde.
