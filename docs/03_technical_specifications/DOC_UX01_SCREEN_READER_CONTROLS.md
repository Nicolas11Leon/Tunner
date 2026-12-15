# Metadatos del Documento
- **ID:** DOC-UX-2026-01
- **Título:** Semántica de partitura y controles de consola
- **Estado:** Approved
- **Fecha:** 2026-12-15
- **Fase:** Global
- **Autor:** Tunner

## 1. Resumen Ejecutivo
Los lectores de pantalla identifican el compás, la nota seleccionada y los controles de la consola.

## 2. Contexto y fundamento
Los lienzos musicales y controles pintados no exponen por sí solos las entidades que representan. La semántica debe usar las mismas notas y acciones del editor.

## 3. Especificación funcional
La partitura comunica compás, nota, duración y permite avanzar o retroceder entre notas. La consola identifica deck, rueda y hot cues, incluyendo el estado de cada punto.

## 4. Diseño técnico
La capa de presentación agrega nodos Semantics a los controles existentes. Las acciones invocan los mismos controladores que la interacción táctil.

## 5. Rendimiento
Los textos se calculan por cambio de selección; el pintado de la partitura mantiene sus capas de repintado.

## 6. Validación
Pruebas semánticas de etiquetas, estados, selección y límites de navegación. Análisis Flutter y CI de regresión.

## 7. Referencias
[Flutter Semantics](https://api.flutter.dev/flutter/widgets/Semantics-class.html)
