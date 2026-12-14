# Plan de Implementación: DSP-05 Worker nativo de espectro

## Metadatos
- **ID:** PLAN-F2-DSP05-2026-001 | **Fase:** Fase 2 | **Estado:** En Progreso
- **ADR:** [ADR-0310](../04_adrs/0310_dsp05_native_spectrum_worker.md)
- **Base:** [Especificación](../03_technical_specifications/dsp05_native_spectrum_worker.md), [UC-286](../02_use_cases/286_uc_dsp05_native_spectrum_worker.md)

## 1. Alcance
Implementar/medir opción C11 de worker FFT con snapshots lock-free para Dart, manteniendo Dart como ruta de producción hasta demostrar beneficio. Incluye worker, buffers fijos, FFI experimental, pruebas diferenciales y benchmark AOT comparable Linux/macOS con latencia, CPU, memoria fija y snapshots perdidos; el pipeline no consume resultados C hasta que exista correlación verificable entre snapshot y frame de audio. Excluye cálculo en callback, cambios de acordes/UI y eliminar fallback.

## 2. Dependencias y riesgos
Usar toolchain C11/Flutter existente; no añadir dependencias sin justificar. Riesgos: ABI, atómicos y assets por plataforma.

## 3. Hoja de ruta
1. [x] Formalizar N/hop/tasa/ventana/escala/tolerancias; preservar API Dart.
2. [x] Añadir hilo C11 fuera del callback, ring acotado, slots con pin versionado y cierre con confirmación de join.
3. [x] Añadir envío opt-in para medir el worker sin sustituir el espectro Dart; nunca consumir snapshots sin identidad de frame.
4. [x] Decidir no ampliar el empaquetado de C11: las medidas AOT no prueban una mejora end-to-end ni de CPU total. Mantener Dart como ruta de producto y FFI opt-in; validar assets por target solo si una medición posterior justifica adoptarlo.
5. [x] Añadir sweep diferencial de bins bajos, medios y cercanos a Nyquist para N=4096/8192, estrés concurrente de 400 publicaciones y estrés sostenido de 10 s con alternancia de geometría; CI #1130 verde.
6. [x] Comparar Dart y C en ejecutables AOT Linux/macOS; registrar percentiles de latencia, CPU de proceso, memoria nativa y snapshots perdidos. CI #1127 completó ambas plataformas; C sigue opt-in porque la latencia de entrega es 2.0–3.1 ms con sondeo de 1 ms y el costo CPU del proceso fue 154–176 µs por ventana.

## 4. Rollback
Desactivar ruta C y volver a Dart; retirar puente si no supera benchmark.

## 5. Definition of Done
- [x] Sin FFT en callback/UI; buffers preasignados; submit/read no esperan y el hilo duerme cuando no hay trabajo.
- [x] Snapshots consistentes y tolerancia diferencial documentada; el pipeline siempre usa el FFT del frame actual en Dart.
- [x] CI remota completa #1123: Linux, Android fallback, MCP AOT, Xvfb, shards y quality gate.
- [ ] Empaquetar y validar el asset C11 por target; Android aún compila únicamente el fallback Flutter.
- [x] Benchmark Linux cuantifica que C no mejora el costo de cálculo; mantenerlo opt-in y no adoptar por defecto.
- [x] CI #1123 valida sweep espectral de dos tamaños FFT y concurrencia publicación/lectura bajo carga; suite focal 7/7.
- [x] CI #1130 valida 10.000 intervalos de estrés con ráfagas, 20 recreaciones alternando N=4096/8192 y snapshots íntegros; shard 2/4 pasó 1.973 tests (10 skips conocidos).
- [x] CI #1127 ejecuta AOT Linux/macOS (300 ventanas por host, 0 descartes) y registra percentiles, CPU, buffers nativos y RSS; Windows/Android permanecen en fallback mientras no tengan asset habilitado.
- [x] ADR, especificación y UC actualizados; spike registra evidencia local.
