# Metadatos del Plan
- **ID:** PLAN-GLOBAL-UX02-2026-01
- **Título:** Recorrido de teclado y controles continuos
- **Fase:** Global
- **Estado:** En Progreso
- **ADR:** N/A; se utiliza el sistema de foco de Flutter.
- **Documento:** [Especificación](../03_technical_specifications/DOC_UX02_KEYBOARD_TRAVERSAL.md)

## 1. Alcance
Excluir espacios ocultos y habilitar controles continuos compartidos.

## 2. Dependencias
Flutter existente, sin dependencias nuevas.

## 3. Ejecución
1. Crear el componente de ajuste por foco.
2. Conectar perillas y faders y limitar el recorrido al espacio visible.
3. Verificar navegación y límites con pruebas de widgets.

## 4. Reversión
Revertir el componente y sus conexiones de presentación.

## 5. Aceptación
- [ ] Tab y Shift+Tab recorren controles visibles.
- [ ] Las flechas ajustan valores dentro del rango.
- [ ] CI y análisis en verde.
