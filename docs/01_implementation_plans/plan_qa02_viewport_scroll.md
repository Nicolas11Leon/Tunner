# Plan QA-02: estabilidad de interacción en pruebas de widget

## Metadatos
- **ID:** PLAN-4-QA-2026-02
- **Fase:** 4; **Estado:** En progreso; **ADR:** N/A, sin cambios de arquitectura.
- **Documento funcional:** [Auditoría técnica](../03_technical_specifications/qa02_viewport_scroll.md)

## 1. Alcance y objetivos
Revisar el inventario de pruebas de widget y corregir interacciones dependientes del tamaño y desplazamiento cuando exista una condición demostrable. Cubrir tres flujos de modales con superficies deterministas y comprobar que cada control sea alcanzable antes del toque. No se altera lógica de producto ni se silencian errores.

## 2. Dependencias y riesgos
Flutter stable 3.41.9 y Dart 3.11.5, conforme al repositorio; sin nuevas dependencias ni FFI. Los cambios afectan exclusivamente la infraestructura de pruebas y no el rendimiento de producción.

## 3. Ejecución
1. Inventariar tests de widget, toques, tamaños explícitos y desplazamientos.
2. Reproducir los flujos candidatos y registrar las condiciones del viewport.
3. En tests modificados, fijar y restaurar la superficie; asegurar visibilidad antes de cada toque sujeto a scroll y tratar fallos de hit-test como errores.
4. Ejecutar casos focalizados y análisis; CI cubrirá la suite completa y regresiones.

## 4. Rollback
Base `a6feabfe`; revertir el commit de QA-02 para restaurar la infraestructura previa.

## 5. Aceptación
- Las pruebas modificadas interactúan con controles alcanzables y restauran el viewport.
- Sin supresiones de errores de overflow o hit-test.
- `flutter analyze --no-pub` y pruebas enfocadas pasan; todos los checks de CI en verde.
- PR independiente hacia `qa` cierra #817.
