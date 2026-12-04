# ADR 0280: Descompositor Polifónico FFT, Gran Pentagrama (Grand Staff) y Extracción DAG de Notación

- **Estado:** Aceptado
- **Fecha:** 2026-12-03
- **Relacionado:** Issue `#486`, Colaboración conjunta con Mateo (`Co-authored-by: Mateo <mateo@tunner.local>`)

## Contexto
Al integrar el módulo polifónico FFT, Gran Pentagrama (claves de Sol + Fa con `brace`), biblioteca curada ampliada y *Partituras Pregrabadas* de bajo/ritmo desde el trabajo de Mateo (`#479` -> `#486`) sobre la arquitectura post-P8 de `qa`, se identificaron tres requisitos estructurales:
1. Mantener la regla `ARCH-07` (cero ciclos SCC Tarjan entre archivos del dominio). Originalmente `EnsembleDecompositionHelper` invocaba `SongDecomposerService.parseMelodyText` mientras `SongDecomposerService` importaba `EnsembleDecompositionHelper`, formando un ciclo `SCC(2)`.
2. Garantizar que `SongDecomposerService.getCuratedLibrary()` retorne instancias precomputadas en $O(1)$ (`identical` entre llamadas) sin reconstruir `SongPackage` en cada acceso.
3. Asegurar que `RealSheetMusicPainter` en modo `InstrumentClef.grandStaff` asigne `staff = 0` (`diatonicStep >= 28`) y `staff = 1` (`diatonicStep < 28`) dentro de `_buildEngravingInputs`, evitando que notas simultáneas en Sol y Fa colapsen en una misma columna de plica y pierdan sus banderillas independientes.

## Decisión
1. **Extracción de `MelodyNotationParser`:** Se extrajo el parser textual (`normalizeNoteName`, `parseMelodyText`, `padUncoveredTicksWithRests`) a `lib/features/song_library/domain/melody_notation_parser.dart`. Tanto `SongDecomposerService` como `EnsembleDecompositionHelper` dependen unidireccionalmente de `MelodyNotationParser`, manteniendo el grafo acíclico.
2. **Caché estático $O(1)$:** Se encapsuló la construcción en `_buildCuratedLibrary()` almacenada en `_curatedLibraryCache`, retornando una vista con referencias idénticas en `getCuratedLibrary()`.
3. **Separación de pentagramas en `RealSheetMusicPainter`:** En `_buildEngravingInputs`, cuando `clef == InstrumentClef.grandStaff`, cada nota calcula `effectiveStaff` según `parsed.diatonicStep >= 28 ? 0 : 1`.

## Consecuencias
- **Positivas:** Cero ciclos SCC nuevos en `import_graph_architecture_test.dart`; renderizado correcto de plicas, banderillas, segundas desplazadas y alteraciones escalonadas en Gran Pentagrama; cumplimiento estricto de tokens US-9 y `ARCH-09`.
- **Negativas / Trade-offs:** Ninguno; la API pública de `SongDecomposerService` se mantiene 100% compatible mediante delegación.
