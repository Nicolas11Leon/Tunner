# PLAN-GLOBAL-QA-DSP05-2026-02

- Estado: En progreso
- Fase: Global
- ADR: N/A
- Documento base: docs/03_technical_specifications/DOC_QA_DSP05_IDENTICAL_WORKER.md

## 1. Alcance
Reducir falsos positivos de CPU cuando el ejecutable DSP utiliza fuentes idénticas. Conservar los demás controles.

## 2. Dependencias
Python estándar y archivos existentes de Dart y C; sin dependencias nuevas.

## 3. Ejecución
1. Comparar fuentes y configuración del benchmark.
2. Condicionar el indicador de CPU y reflejarlo en el informe.
3. Ejecutar pruebas del comparador y revisar CI.

## 4. Rollback
Revertir el cambio del comparador para recuperar el umbral anterior.

## 5. Aceptación
Los cambios DSP mantienen el control de CPU y procesamiento; la identidad de fuentes se prueba explícitamente.
