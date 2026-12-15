# Plan de implementación

- ID: PLAN-FASE3-PEDAGOGY-2026-02
- Fase: Fase 3
- Estado: En Progreso
- ADR: [0353](../04_adrs/0353_slow_practice.md)
- Documento: [Especificación](../01_product_vision/doc_pedagogy02_slow_practice.md)

## 1. Alcance
Progresión de tempo tras tres ejecuciones limpias; control desde la paleta de comandos.

## 2. Dependencias
Dart y transporte existente. Sin dependencias nuevas.

## 3. Ejecución
1. Modelar etapas y criterios.
2. Integrar con informes al terminar la obra.
3. Exponer activación y progreso.
4. Validar análisis y pruebas.

## 4. Rollback
Revertir el commit del cambio.

## 5. Aceptación
Tres ejecuciones limpias avanzan una etapa; un fallo reinicia la cuenta. CI aprobado.

### Corrección de integración: límite de controlador
CI detectó 705 líneas en el controlador del metrónomo. Se extraerá la rutina de calentamiento a un controlador dedicado que conserva el contexto y los métodos públicos delegados. Se verificarán el límite de 700 líneas y las pruebas del metrónomo y de práctica lenta.
