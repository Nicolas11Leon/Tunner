# ADR 0217: CI exclusivamente en runners Linux

- **Estado:** Aceptado
- **Fecha:** 2026-11-30
- **Reemplaza parcialmente:** el contrato multiplataforma de A2-US-0.4 (punto 4 de la Decision del [ADR 0211](0211_acoustic_and_musical_truth_corpus_ci_gate.md))
- **Nota de numeracion:** originalmente publicado como `0215_ci_linux_only_runners.md`; renumerado a 0217 porque el numero 0215 ya correspondia al ADR de descarga de computo pesado a Isolates.

## Contexto

El pipeline `ci.yml` ejecutaba analisis y tests en una matriz ubuntu/windows/macOS y compilaba cinco targets (Linux, Windows, macOS, iOS, Android). Los runners macOS y Windows son los de mayor coste por minuto y los mas lentos (los jobs de macOS superaban los 15 minutos y fallaban de forma intermitente por cortes del runner sin causa en el codigo), lo que retrasa la integracion de cada PR hacia `qa`.

## Decision

- Los jobs generales de CI se ejecutan en `ubuntu-latest`; las excepciones específicas requieren ADR y scope limitado.
- Se eliminan la matriz `matrix-unit-tests` (duplicaba analisis y tests ya cubiertos por `ci-quality-gate`), `build-windows` y `build-macos` (macOS e iOS).
- Se conservan: calidad y cobertura >= 70%, `flutter build linux`, `flutter build apk`, E2E del servidor MCP AOT y tests de integracion bajo Xvfb.
- El test de contrato `a2_us_0_4_ci_pipeline_contract_test.dart` permite solo la excepción AOT documentada; no se habilitan matrices generales Windows/macOS.

## Excepción acotada: validación AOT de DSP-05 (2026-12-14)

El worker C11 se compila y carga en POSIX y su API incluye métricas dependientes del host; medir únicamente en Linux no detecta diferencias de scheduler y runtime de macOS. Se añade el job `DSP-05 AOT Benchmark (macos-latest)` junto a Linux, limitado al benchmark sintético del worker. No ejecuta la matriz general de tests ni compila un release Flutter macOS. Esta excepción específica prevalece sobre la prohibición general del runner macOS; Windows y otros jobs de plataforma siguen excluidos.

## Consecuencias

- Menor coste y menor tiempo de feedback por PR.
- Las regresiones especificas de Windows o iOS no se detectan automaticamente en PR. Deben verificarse manualmente o mediante un job programado antes de un release. El job DSP-05 en macOS no certifica el producto completo.
- Los scripts `build_native_dsp.ps1` y `build_mcp_cli.ps1` se mantienen en el repositorio pero no se ejercitan en CI.
