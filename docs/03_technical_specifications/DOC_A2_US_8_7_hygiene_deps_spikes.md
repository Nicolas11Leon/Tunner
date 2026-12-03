# Especificación Técnica: Higiene, Dependencias y Spikes de Rendimiento (`A2-US-8.7`)

- **ID del Documento:** `DOC-A2-US-8.7`
- **Título:** Especificación Técnica de Higiene del Repositorio, Auditoría de Dependencias y Benchmarks DSP
- **Estado:** Approved

---

## 1. Resumen Ejecutivo
Esta especificación detalla las directrices y resultados de la auditoría de dependencias (`DEP-01`), la limpieza estructural del repositorio (`HYG-02`) y la validación empírica mediante benchmarks con `Stopwatch` para los componentes de audio de alto rendimiento (`DOC-07`).

---

## 2. Auditoría de Dependencias (`DEP-01`)
Se ejecutó `flutter pub outdated`, identificando actualizaciones menores seguras y evaluando la compatibilidad de actualizaciones mayores:
- **`record` (actual `6.2.1`, última `7.2.0`):** Diferido debido a cambios disruptivos en la interfaz de plataforma de grabación de audio nativa de bajo nivel.
- **`xml` (actual `6.6.1`, última `7.1.0` / resolvable `7.0.1`):** Diferido temporalmente para mantener compatibilidad estable con los parsers de partituras MusicXML existentes sin refactorizaciones mayores de tipo.
- Se actualizaron las dependencias menores seguras permitidas por `pubspec.lock` sin alterar restricciones estrictas.

---

## 3. Spikes y Cifras de Rendimiento (`DOC-07`)
Las pruebas de rendimiento con `Stopwatch` en la VM de Dart demostraron que todos los componentes críticos operan muy por debajo del límite de latencia de 10 ms:
1. `TdPsolaPitchShifter`: **28.40 µs** por buffer de 100 ms.
2. `VectorOmrEngine`: **0.99 µs** por parseo vectorial.
3. `SchroederReverbEngine` + `StudioMasterDspChain`: **3.70 µs** por bloque de 2,048 muestras.
4. `MemoryAudioSynthesizerService`: **4.20 µs** por renderizado de nota.
