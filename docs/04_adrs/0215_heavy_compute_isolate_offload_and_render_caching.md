# ADR 0215: Descarga de Computo Pesado a Isolates, Lectura Vectorizada SF2 y Cache de Renderizado (Auditoria v2 - A2-US-1.7)

- **Estado:** Aprobado
- **Fecha:** 2026-11-30
- **Autor:** Equipo Tunner
- **Documento Base:** [DOC-AUDIT-2026-002](../05_audits/2026-11-29_auditoria_forense_integral_v2.md) y [DOC-PERF-2026-107](../03_technical_specifications/heavy_compute_isolate_offload_specification.md)

---

## 1. Contexto

En `DOC-AUDIT-2026-002` (`UI-07`, `UI-11`, `SEC-06`, `SYN-27`, `SYN-36`) se identificaron cinco rutas donde operaciones CPU-intensivas de larga duracion se ejecutaban de manera sincrona en el Isolate principal de UI o se recalculaban innecesariamente en cada tick de reproduccion y rebuild de widgets, manteniendo un alto riesgo de caida de FPS y ANR mientras se preservan las fronteras estrictas de Clean Architecture (`ARCH-1` / `ARCH-09`).

---

## 2. Decision

1. **Isolates siempre en Capas Externas al Dominio (`ARCH-09`):**
   - Ningun archivo bajo `/domain/` importa `dart:isolate`. Todo `Isolate.run` reside en `/data/`, `/infrastructure/` o `/presentation/`.
2. **Lectura Vectorizada Segura en `Sf2Parser` (`SYN-36`):**
   - En `Sf2Parser._parseSdtaList`, cuando el desplazamiento absoluto `rawBytes.offsetInBytes + subDataOffset` en el `ByteBuffer` es par y el host es little-endian sin truncamiento, se retorna `Int16List.view` en tiempo O(1).
   - Cuando el desplazamiento es impar o existe truncamiento parcial, se copia a un `Uint8List` alineado mediante `setRange` y se envuelve con `Int16List.view`, garantizando paridad bit-exacta sin excepciones de alineacion.
   - `SoundFontSynthesizerService.loadSoundFontFromBytesAsync` ejecuta `Sf2Parser.parse` dentro de `Isolate.run`.
3. **Unzip/SHA-256 y PDF en `Isolate.run` + Suscripcion Selectiva (`SEC-06`, `UI-11`):**
   - `TunnerPackageCodecService.decodePackageAsync` y `TunerViewModel.importProjectFromTunnerBytesAsync` ejecutan la decodificacion y verificacion criptografica en `Isolate.run`.
   - `PedagogicalReportModal` migra `context.watch<TunerViewModel>()` a `context.select(...)` sobre el resumen de KPIs y exporta via `exportPedagogicalReportPdfAsync` en `Isolate.run`. `ScoreEditorController` expone tambien `exportActiveScoreToPdfAsync`.
4. **Memoizacion y `shouldRepaint` Real en Comparador Espectral (`UI-07`):**
   - `SpectralComparisonPoint` y `SpectralComparisonResult` implementan `==` y `hashCode` estructurales.
   - `SpectralComparatorModal` memoiza por `(takeA.id, takeB.id)` (y firma de pistas) y calcula fuera de `build()` via `Isolate.run`, evitando todo recalculo al avanzar el playhead.
5. **Cache de Mixdown WAV del Timeline (`SYN-27`):**
   - `MediaVaultViewModel` mantiene una cache de mixdown indexada por firma de pistas audibles, mute/solo, volumen y clips. El renderizado inicial y el recorte desde `fromMs` se delegan a `Isolate.run`, evitando resintesis en `play` y `seekPlayheadMs`.

---

## 3. Consecuencias

### 3.1 Positivas
- Mantiene el Isolate de UI libre de bloqueos por computo pesado (< 16 ms de latencia de event loop).
- Preserva al 100% la pureza de `domain/` y las fronteras `presentation/ -x-> data/` verificadas por `arch_1_clean_architecture_boundaries_test.dart`.
- Conserva las APIs sincronas existentes para compatibilidad con consumidores legacy y pruebas unitarias deterministas.

### 3.2 Compromisos y Mitigaciones
- Los objetos transferidos a `Isolate.run` deben permanecer libres de closures y recursos nativos no enviables; se valida mediante la suite `test/core/performance/a2_us_1_7_heavy_compute_isolate_offload_test.dart`.
