# ADR-0264: Cuantizacion por Onsets Absolutos sobre PPQ 960 con Tresillos Opcionales

- **Estado:** Aceptado
- **Fecha:** 2026-12-03
- **Historia:** A2-US-7.2 (#369) [S1] (`DSP-08`, `DSP-24`)

## Contexto

La cuantizacion ritmica previa en `RhythmicQuantizer`, `UnifiedTranscriptionPipeline`, `AudioToScoreTranscriptionEngine` y `LiveTranscriptionEngine` operaba nota-a-nota sobre la rejilla legacy de 16 semicorcheas por compas (`ticksPerQuarter = 4`), presentando cuatro fallos estructurales:
1. Acumulacion de deriva temporal al redondear duraciones relativas secuenciales en lugar de anclar onsets y offsets a la linea temporal global.
2. Tope duro en `16` semicorcheas (`quantizeDuration`), impidiendo representar notas sostenidas mayores a un compas de 4/4.
3. Imposibilidad de representar tresillos (`320` y `160` ticks en PPQ 960) y ausencia de ligaduras (`isTiedToNext` / `tiedFromPrevious`) al dividir figuras entre compases o dentro del mismo compas.
4. En `LiveTranscriptionEngine`, cuando se utilizaban timestamps (`timestampMs` o `clockMsProvider`), el delta `dtMs` entre el frame anterior y el actual se asignaba al frame entrante en lugar del estado previo.

## Decision

1. **Cuantizacion por Onsets Absolutos sobre PPQ 960:** `UnifiedTranscriptionPipeline` y `AudioToScoreTranscriptionEngine` proyectan `startMs` y `endMs` de cada segmento mediante `msToTicks(..., TempoMap)` y los ajustan independientemente con `RhythmicQuantizer.quantizeAbsoluteTick960(..., allowTriplets: allowTriplets)`. El proyecto de salida utiliza `schemaVersion = 2` y `ticksPerQuarter = 960`.
2. **Descomposicion Canonica y Ligaduras:** Se elimina el tope de 16 semicorcheas. Cualquier duracion mayor a un compas o no canonica se descompone en figuras canonicas encadenadas mediante `isTied` (`isTiedToNext`) y `tieStop` (`tiedFromPrevious`).
3. **Tresillos Opcionales:** Se introduce `allowTriplets` (por defecto `false` en `UnifiedTranscriptionPipeline` y `AudioToScoreTranscriptionEngine` para evitar falsos tresillos en pasajes binarios con jitter, y activable explicitamente para habilitar `160` y `320` ticks por pulso).
4. **Compatibilidad Legacy Controlada:** `VocalScoreConverter` conserva por defecto `ticksPerQuarter = 4` escalando desde la cuantizacion PPQ 960 para no romper consumidores v1 existentes.
5. **Asignacion de `dt` en `LiveTranscriptionEngine`:** En modo timestamp, `dtMs` se suma al estado previo (`_candidate` o `_silenceAccumulatedMs`) antes de evaluar la transicion del frame actual.

## Consecuencias

- **Positivas:** Cero deriva acumulada en grabaciones largas; soporte completo para notas sostenidas multi-compas y tresillos de corchea/semicorchea; coherencia temporal exacta en transcripcion en vivo por reloj.
- **Negativas / Riesgos:** Los consumidores de `AudioToScoreTranscriptionEngine` y `UnifiedTranscriptionPipeline` reciben partituras en `PPQ = 960` (`ticksPerQuarter = 960`); cualquier codigo que asuma `16` ticks por compas debe leer `measure.expectedTotalTicks` o `score.tickToPpq960Scale`.
