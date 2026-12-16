# Plan de implementación

- ID: PLAN-FASE3-PEDAGOGY-2026-16
- Título: Cursor sincronizado al secuenciador
- Fase: Fase 3
- Estado: En progreso
- ADR: [0347](../04_adrs/0347_native_score_clock.md)
- Documento: [Especificación](../01_product_vision/doc_pedagogy16_clock.md)

## 1. Alcance
Proyectar el transporte nativo al cursor de la partitura activa.
## 2. Dependencias
Contrato de secuenciador existente y Flutter estable; sin bibliotecas nuevas.
## 3. Ejecución
1. Crear proyección de ticks a compases.
2. Integrar carga y transporte mediante el contrato.
3. Consultar el cursor desde el pintor.
4. Verificar análisis y pruebas de transporte y arquitectura.
## 4. Rollback
Revertir el cambio para recuperar el reloj local.
## 5. Aceptación
Pruebas de proyección y transporte correctas; CI de QA en verde.
