# ADR 0217: CI exclusivamente en runners Linux

- **Estado:** Aceptado
- **Fecha:** 2026-11-30
- **Reemplaza parcialmente:** el contrato multiplataforma de A2-US-0.4 (punto 4 de la Decision del [ADR 0211](0211_acoustic_and_musical_truth_corpus_ci_gate.md))
- **Nota de numeracion:** originalmente publicado como `0215_ci_linux_only_runners.md`; renumerado a 0217 porque el numero 0215 ya correspondia al ADR de descarga de computo pesado a Isolates.

## Contexto

El pipeline `ci.yml` ejecutaba analisis y tests en una matriz ubuntu/windows/macOS y compilaba cinco targets (Linux, Windows, macOS, iOS, Android). Los runners macOS y Windows son los de mayor coste por minuto y los mas lentos (los jobs de macOS superaban los 15 minutos y fallaban de forma intermitente por cortes del runner sin causa en el codigo), lo que retrasa la integracion de cada PR hacia `qa`.

## Decision

- Todos los jobs de CI se ejecutan en `ubuntu-latest`.
- Se eliminan la matriz `matrix-unit-tests` (duplicaba analisis y tests ya cubiertos por `ci-quality-gate`), `build-windows` y `build-macos` (macOS e iOS).
- Se conservan: calidad y cobertura >= 70%, `flutter build linux`, `flutter build apk`, E2E del servidor MCP AOT y tests de integracion bajo Xvfb.
- El test de contrato `a2_us_0_4_ci_pipeline_contract_test.dart` pasa a exigir que el workflow no contenga runners Windows/macOS.

## Consecuencias

- Menor coste y menor tiempo de feedback por PR.
- Las regresiones especificas de Windows, macOS o iOS ya no se detectan automaticamente en PR. Deben verificarse manualmente o mediante un job programado antes de un release de esas plataformas.
- Los scripts `build_native_dsp.ps1` y `build_mcp_cli.ps1` se mantienen en el repositorio pero no se ejercitan en CI.
