# ADR 0214: Catalogo Filtrable de Instrumentos y Puente de Exportacion de Particellas hacia la Consola de Beats

## Estado
Aprobado (Approved) - 2026-11-30

## Contexto
Aunque `InstrumentProfileEntity.standardInstruments` cuenta con 42 instrumentos orquestales, etnicos y modernos, `SongDecomposerModal` solo exponia presets fijos y `DjTrackLoaderModal` cargaba unicamente la mezcla general del `SongPackage` sin permitir exportar particellas individuales ni compensar su transposicion escrita al enviarlas a los Decks de la Consola de Beats.

## Decisión
1. **Selector por Familia en `SongDecomposerModal`:**
   - Incorporar filtro por `InstrumentFamily` y seleccion libre de instrumentos desde `InstrumentProfileEntity.standardInstruments`, mostrando su clave (`Sol`, `Fa`, `Do`, `Grand Staff`) y transposicion.
2. **Sintesis de Particellas en `DjAudioProcessor`:**
   - Añadir `synthesizeInstrumentPartTrack(SongPackage song, InstrumentPartEntity part, {required String deckId, int durationMs = 16000})` compensando automaticamente `concertMidi = writtenMidi + part.transpositionSemitones` y diferenciando envolvente/armonicos segun `EnsembleVoiceRole` (`bassLine`, `sopranoLead`, `innerHarmony`, `fullPolyphonic`).
3. **Carga Directa en `DjConsoleViewModel` y `DjTrackLoaderModal`:**
   - Exponer `loadSongPartToDeck` / `loadSongPartToDeckAsync` y renderizar chips de particellas en la pestaña de Repertorio para enviar cualquier instrumento a Deck A o Deck B con un clic.

## Consecuencias
### Positivas
- Integracion bidireccional real entre composicion polifonica y mezcla en la Consola de Beats sin latencia ni archivos temporales obligatorios.
- Instrumentos transpositores suenan en tono de concierto exacto al mezclarse entre Decks.
### Negativas / Mitigaciones
- Incremento moderado de chips en listas largas; mitigado con filtro por familia y scroll horizontal compacto.
