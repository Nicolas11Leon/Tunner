# ADR 0213: Motor FFT Radix-2 Eager Multi-Instrumento, Biblioteca Precomputada y Gran Pentagrama SMuFL

## Estado
Aprobado (Approved) - 2026-11-30

## Contexto
Tras la actualizacion arquitectonica del repositorio (`23387a5`), el descompositor (`SongDecomposerService`) continuaba limitado a entrada textual monofonica sin acordes ni separacion de particellas por clave/transposicion, y `RealSheetMusicPainter` carecia de soporte para sistema doble de piano (`grandStaff`) y plicas unificadas en acordes.

## Decisión
1. **Dominio (`lib/features/song_library/domain/` e `instrument/`):**
   - Incorporar `InstrumentClef.grandStaff` y `FftPolyphonicInstrumentDecomposer` (FFT Cooley-Tukey Radix-2 con tablas Hann/twiddle y buffers `Float64List` pre-alocados sin lazy computation, rango $A_0..C_8$).
   - Incorporar `EnsembleSlotEntity`, `EnsemblePresetEntity`, `InstrumentPartEntity` y extender `SongPackage` preservando `stemScores`.
2. **Servicio de Descomposicion:**
   - Precomputar `_precomputedCuratedLibrary` de forma eager con 6 obras canonicas.
   - Soportar acordes (`[...]` / `+`) y voces paralelas (`&`) en `parseMelodyText`, asi como `decomposeForInstruments` y `decomposeAudioSamplesWithFft`.
3. **Renderizado SMuFL y UI:**
   - Rediseñar `drawGClef`, `drawFClef` y añadir `drawBrace` en `SmuflGlyphPathEngine`.
   - Integrar `InstrumentClef.grandStaff`, agrupacion de acordes y selector de particellas en `RealSheetMusicPainter`, `TunerViewModel`, `CompositionNotationWorkspaceView` y `SongDecomposerModal`.

## Consecuencias
### Positivas
- Compatibilidad total con `stemScores`, armaduras (`keySignatureFifths`), bucles A/B y *ghost hover* introducidos en `23387a5`.
- Analisis polifonico en $O(N \log N)$ sin alocaciones por frame.
### Negativas / Mitigaciones
- Mayor consumo de memoria estatica fija (pocos KB para tablas FFT y 6 obras curadas), mitigado por su tamaño acotado y acceso $O(1)$.
