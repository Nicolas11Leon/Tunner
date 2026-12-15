# Plan de implementación
- ID: PLAN-FASE3-PEDAGOGY-2026-17
- Fase: Fase 3
- Estado: En Progreso
- ADR: [0352](../04_adrs/0352_virtual_lesson_keyboard.md)
- Documento: [Especificación](../01_product_vision/doc_pedagogy17_virtual_keyboard.md)

## 1. Alcance
Practicar lecciones guiadas con teclado virtual y físico.
## 2. Dependencias
Reutilizar Flutter, conversión de altura y sintetizador existentes.
## 3. Ejecución
1. Definir mapa de teclas.
2. Conectar entrada virtual al evaluador.
3. Implementar teclado y selector de lecciones.
4. Validar análisis y pruebas.
## 4. Rollback
Revertir el PR restaura la entrada por micrófono.
## 5. Aceptación
Pulsaciones y liberaciones correctas, análisis y CI verdes.
