# Caso de Uso 265: Descompositor Polifónico FFT, Gran Pentagrama (Grand Staff) y Partituras Pregrabadas de Bajo/Ritmo

## 1. Descripción General
Permite descomponer señales PCM polifónicas (rango $A_0 = 27.5\text{ Hz}$ a $C_8 = 4186\text{ Hz}$) mediante FFT Radix-2 real en partes instrumentales transpuestas (42 instrumentos por familia), renderizar partituras en Gran Pentagrama (claves de Sol y Fa unidas por llave SMuFL `brace` con separación de pentagramas por altura), precomputar en $O(1)$ la biblioteca curada y las *Partituras Pregrabadas* de ritmos de bajo, y exportar partes individuales o grooves directamente a los Decks A/B de la Consola de Beats.

## 2. Actores
- **Estudiante / Músico:** Selecciona obras, configura ensambles de 42 instrumentos, visualiza partes individuales o Gran Pentagrama y carga grooves/partes a los decks de práctica.
- **Motor DSP Offline:** `FftPolyphonicInstrumentDecomposer` y `EnsembleDecompositionHelper` / `MelodyNotationParser`.
- **Motor de Grabado SMuFL:** `RealSheetMusicPainter` y `SmuflGlyphPathEngine`.

## 3. Precondiciones
- El repositorio opera 100% offline en Dart puro dentro de `lib/core/music_domain/` y `lib/features/song_library/domain/` sin ciclos SCC (`ARCH-07`) ni dependencias de UI o `dart:io` (`ARCH-09`).
- Los tokens de diseño (`StudioThemeScope.tokensOf(context)`) y `StudioIcon` se usan en toda la UI nueva.

## 4. Diagrama de Casos de Uso
```mermaid
flowchart LR
  User((Músico)) --> UC1[Descomponer PCM por FFT en Ensamble]
  User --> UC2[Visualizar Gran Pentagrama Sol+Fa]
  User --> UC3[Explorar Partituras Pregrabadas de Bajo/Ritmo]
  User --> UC4[Exportar Parte Instrumental a Deck A/B]
```

## 5. Diagrama de Secuencia
```mermaid
sequenceDiagram
  participant UI as SongDecomposerModal / DjTrackLoaderModal
  participant Svc as SongDecomposerService
  participant Helper as EnsembleDecompositionHelper
  participant FFT as FftPolyphonicInstrumentDecomposer
  participant Painter as RealSheetMusicPainter

  UI->>Svc: decomposeAudioSamplesWithFft(samples, slots)
  Svc->>Helper: decomposeAudioSamplesWithFft(...)
  Helper->>FFT: analyzeFrame(window)
  FFT-->>Helper: Peak frequencies & MIDI candidates
  Helper-->>Svc: SongPackage(instrumentParts)
  Svc-->>UI: SongPackage
  UI->>Painter: paint(GrandStaff, instrumentParts)
```

## 6. Flujo Principal y Postcondiciones
1. **Biblioteca Precomputada ($O(1)$):** `SongDecomposerService.getCuratedLibrary()` y `getPrerecordedRhythmBassLibrary()` retornan instancias cacheadas inmutables con `isValidScore == true`.
2. **Descomposición FFT:** `FftPolyphonicInstrumentDecomposer` analiza ventanas PCM con FFT Radix-2 + ventana Hann, asignando voces a `InstrumentPartEntity` con transposición escrita opcional.
3. **Gran Pentagrama:** `RealSheetMusicPainter` separa `staff = 0` (`diatonicStep >= 28`, Sol) y `staff = 1` (`diatonicStep < 28`, Fa), dibuja la llave `drawBrace`, ambas claves y plicas/banderillas independientes por pentagrama.
4. **Exportación a Consola DJ:** `DjAudioProcessor.synthesizeInstrumentPartTrack` sintetiza cualquier `InstrumentPartEntity` y `DjVmTrackLoaderController.loadSongPartToDeck` la carga en Deck A o B.

## 7. Flujos Alternativos y de Error
- Si la señal PCM es silenciosa o no tiene picos por encima del umbral espectral, `analyzeFrame` retorna `isSilent == true` y se rellenan compases con silencios (`padUncoveredTicksWithRests`).
- Si un token de notación es inválido o un silencio (`_`, `R`, `Sil`), `MelodyNotationParser` genera un `HierarchicalNote.rest` conservando la métrica exacta del compás.
