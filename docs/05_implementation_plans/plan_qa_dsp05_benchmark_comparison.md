# PLAN-GLOBAL-QA-DSP05-2026-01

- Título: Comparación reproducible del benchmark DSP-05
- Fase: Global
- Estado: En progreso
- ADR: N/A
- Documento base: docs/03_technical_specifications/DOC_QA_DSP05_BENCHMARK_COMPARISON.md

## 1. Alcance
Identificar FFT idéntica y autocontenida para evitar bloqueos por variación del
runner. Incluye workflow, comparador y pruebas; conserva las demás puertas.

## 2. Dependencias
Python 3 y Flutter existentes. Sin dependencias nativas nuevas.

## 3. Ejecución
1. Verificar igualdad de archivos e importaciones del SDK.
2. Informar la métrica FFT y conservar los controles de cambios reales.
3. Ejecutar pruebas del comparador y revisar el CI.

## 4. Rollback
Revertir el commit de este cambio para restaurar el control anterior.

## 5. Aceptación
- [ ] Comparación de FFT modificada bloquea regresiones.
- [ ] Worker y CPU bloquean regresiones con FFT idéntica.
- [ ] CI completo aprobado.
