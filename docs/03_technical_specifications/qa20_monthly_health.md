# DOC-QA-2026-020 — Salud técnica mensual

- Estado: Review
- Fecha de creación y modificación: 2026-12-15
- Fase: Global
- Autor: Mantenedor del proyecto

## 1. Resumen ejecutivo
El flujo mensual genera un informe reproducible de tamaño de fuentes, cobertura, ciclos de dependencias e incidencias abiertas.

## 2. Contexto y fundamento
Las métricas proceden del árbol de la revisión ejecutada. La cobertura es la proporción de líneas instrumentadas ejecutadas; los componentes fuertemente conexos se obtienen con Tarjan.

## 3. Especificación funcional
REQ-01: ejecutar mensualmente y permitir ejecución manual.
REQ-02: publicar un resumen Markdown y un artefacto con las métricas.
REQ-03: excluir pull requests del conteo de incidencias y expresar cobertura como líneas cubiertas sobre instrumentadas.
Si faltan datos o falla una consulta, el flujo falla explícitamente.

## 4. Diseño técnico
Un script Dart de herramientas reutiliza el analizador de dependencias del proyecto y lee LCOV. GitHub Actions ejecuta las pruebas y consulta el total de incidencias con permiso de lectura. No hay cambios en dominio ni presentación.

## 5. Rendimiento
El análisis recorre fuentes una vez por ejecución; se ejecuta fuera de la aplicación. Las pruebas completas determinan el coste dominante.

## 6. Validación
Probar el cálculo con entradas pequeñas, comprobar el formato del informe y ejecutar el flujo manualmente en GitHub.

## 7. Referencias
- Analizador: test/core/architecture/import_graph/import_graph_analyzer.dart
- LCOV: https://github.com/linux-test-project/lcov

## Activación
GitHub ejecuta la programación desde la rama predeterminada. El flujo debe llegar a esa rama para activarse; la ejecución programada analiza qa. La ejecución manual analiza la rama seleccionada. Los cuatro fragmentos de cobertura se combinan por archivo y línea.
