# PLAN-GLOBAL-QA01-2026-03

- Estado: En progreso
- Fase: Global
- ADR: N/A
- Documento base: docs/03_technical_specifications/DOC_QA01_RACK_COVERAGE.md

## 1. Alcance
Cubrir rutas del controlador del Rack y la interacción del teclado virtual; el objetivo global de #810 se evalúa por separado.

## 2. Dependencias
Dart y flutter_test existentes.

## 3. Ejecución
1. Medir pruebas existentes.
2. Añadir escenarios de error del Rack y pulsación del teclado de lecciones.
3. Verificar LCOV, análisis y regresión.

## 4. Rollback
Revertir pruebas y documentación de esta ampliación.

## 5. Aceptación
Pruebas deterministas en verde y aumento medido de cobertura sin alterar producción.

## Corrección de CI Android
Las respuestas HTTP 429 de Maven Central impidieron descargar Kotlin y ASM. CI habilita el espejo de Google Cloud antes de Maven Central; las fuentes habituales permanecen como respaldo. La compilación Android local con el espejo terminó correctamente.
