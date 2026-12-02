A2-US-3.5: Modelo de canción completa: partes, notas expresivas, forma y cifrado

Closes #335

- Implementación del modelo de dominio puro en Dart (`lib/core/domain/theory/`) para partituras y obras completas (`FullSongScore`).
- Inclusión de `Part` con instrumentId, gmProgram, bank, channel, staves, transposition y range.
- Inclusión de `ExpressiveNote` con altura opcional, duración, voz, ligadura (`NoteTie`), velocidad, dinámica, articulaciones, slur, lyric y grace.
- Inclusión de `TheoryMeasure` con validación estricta por voz contra `TimeSignature`.
- Inclusión de `SongForm` y `Section` con repeticiones, voltas y comandos de navegación (D.C., D.S., Coda).
- Inclusión de `ChordTrack` (`ChordSymbol`), `SongMetadata` y `GmPercussionMap`.
- Documentación técnica, ADR 0231 y plan de implementación redactados sin emojis.
- Pruebas unitarias completas en `test/core/domain/theory/a2_us_3_5_full_song_model_test.dart`.
