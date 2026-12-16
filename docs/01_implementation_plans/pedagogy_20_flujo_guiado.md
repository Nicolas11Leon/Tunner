# PLAN-GLOBAL-PEDAGOGY-2026-20: Prueba de sesión guiada

- Fase: Global
- Estado: Review (alcance parcial)
- ADR: N/A, sin cambios de arquitectura
- Documento base: [Especificación](../03_technical_specifications/pedagogy_20_flujo_guiado.md)

## 1. Alcance
Verificar catálogo, inicio, solicitud de tono guía, evaluación de tono incorrecto y correcto, transición de pasos y resultado final. Excluye micrófono y salida de audio reales. Quedan pendientes una prueba de aplicación completa en dispositivo y la verificación de un reporte cuantitativo visible.

## 2. Dependencias y tecnologías
Flutter y contratos existentes, sin dependencias nuevas ni FFI. Prueba determinista con entradas simuladas.

## 3. Ejecución
1. Montar vista real con controlador y servicios falsos en sus límites.
2. Interactuar con catálogo y tono guía; alimentar muestras de cada nota.
3. Verificar contadores, precisión, finalización y presentación; ejecutar pruebas y análisis.

## 4. Rollback
Revertir el commit basado en 4ce967ee9e385bec30f0851d17cd65dcb9ed114f.

## 5. Aceptación
Prueba y regresiones pasan; sin cambios en dependencias ni ciclos; revisión del mantenedor antes de merge.
