# ADR 0243: Grabacion Real del Bus Maestro, Toma del Usuario en Mixdown y Pipeline Real del Media Vault

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Relacionado con:** `A2-US-4.9`, Issue `#349`, `A2-US-4.6`, `A2-US-4.2`, `A2-US-2.4`, `ADR 0240`, `ADR 0237`

## Contexto
Tras completar el motor pull nativo `miniaudio` (`A2-US-4.2`) y el render offline unificado (`A2-US-4.6`), persistian tres vacios en el flujo de grabacion y mezcla:
1. **Grabacion maestra desconectada del grafo nativo:** `StudioMasterCaptureService` abria el archivo WAV pero dependia unicamente de llamadas externas a `appendStereoSamples`. `NativeAudioEngineFfi` no exponia un tap lock-free del bus maestro final (post-ganancia y post-limitador), y el boton `REC MASTER` en `MasterStripPanel` permanecia deshabilitado (`onPressed: null`, etiqueta `REC MASTER (FASE 4)`) desde `A2-US-2.4`.
2. **Toma del usuario ignorada y sin remuestreo:** `ScoreEditorController.exportStemsAndMidi` nunca leia los bytes WAV del archivo grabado por `practice_recorder` (`recordedTake.filePath`), y `StemAudioSynthesizer` pegaba `recordedPcmBytes` con una cabecera fija al `sampleRate` de destino sin decodificar via `CanonicalWavCodec`/`OfflineWavDecoder`, sin remuestrear y sin mezclar la toma dentro de `master_mixdown.wav`.
3. **Mixdown simplificado del `media_vault`:** `TimelineMixdownIsolateHelper` sumaba muestras crudas sin remuestrear desde `asset.sampleRate`, `TimelineClipEntity` carecia de propiedades de recorte (`trimStartMs` / `trimEndMs`), los clips MIDI sin `pcmSamples` emitian un clic de 440 Hz en lugar de sintetizarse con instrumentos reales, y la salida aplicaba recorte duro (`hardClipLimit`) en lugar de un limitador maestro.

Adicionalmente, las reglas de arquitectura (`ARCH-01` / `ARCH-07`) prohiben que `lib/core/` importe `lib/features/`, por lo que `StudioMasterCaptureService` (`lib/core/audio/infrastructure/`) no puede depender directamente de `NativeAudioEngineFfi` (`lib/features/audio_synthesizer/data/`).

## Decision
1. **Puerto puro `IMasterBusAudioTap` + anillo SPSC lock-free en C11:**
   - Se extiende `TunnerAudioEngine` (`native/engine/tunner_audio_engine.h/.c`) con un anillo SPSC preasignado (`master_capture_ring` de 65536 tramas estereo) activado atomicamente sin asignaciones dinamicas ni bloqueos en el callback de audio, exportando `tunner_engine_set_master_capture_enabled` y `tunner_engine_read_master_pcm`.
   - Se define el contrato puro `IMasterBusAudioTap` en `lib/core/audio/domain/i_master_bus_audio_tap.dart`, implementado por `NativeAudioEngineFfi` e inyectable en `StudioMasterCaptureService` (`lib/core/audio/infrastructure/studio_master_capture_service.dart`), respetando estrictamente el aislamiento `core` <- `features`.
   - Se reactiva el control `REC MASTER` / `GRABANDO` en `MasterStripPanel` conectado a `startMasterRecording` / `stopMasterRecording`, manteniendo intactos los marcadores de `A2-US-2.4` para funciones cuyo motor tiempo real no forma parte de esta historia (EQ/Comp master y EQ DJ en este branch).
2. **Remuestreador y limitador maestro compartidos en `lib/core/audio/domain/`:**
   - Se implementan `AudioResampler` (calidad `windowedSinc` con kernel Lanczos/Hann de 16 taps y `linear` seleccionable) y `OfflineMasterLimiter` (limitador look-ahead de fase cero para mezcla offline) en Pure Dart, reutilizados tanto por `StemAudioSynthesizer` como por `TimelineMixdownIsolateHelper` para eliminar duplicacion logica.
3. **Integracion real de toma del usuario en `practice_recorder` y `audio_synthesizer`:**
   - `PracticeRecorderController` y `ScoreEditorController` cargan de disco/gateway los bytes WAV reales de la toma activa; `StemAudioSynthesizer` decodifica via `CanonicalWavCodec.decode`, remuestrea al `sampleRate` destino, incluye la toma en `master_mixdown.wav` y genera el stem estereo canonico `user_recorded_take.wav`.
4. **Mixdown multitrack real del `media_vault`:**
   - `TimelineClipEntity` incorpora `trimStartMs` y `trimEndMs` retrocompatibles con JSON; `TimelineMixdownIsolateHelper` remuestrea cada pista desde su `sampleRate` nativo, aplica el recorte `[trimStartMs, trimEndMs]`, extrae eventos MIDI SMF reales (incluyendo Program Change `0xC0`, Bank Select `CC0/CC32`, percusion en canal 9 banco `128`, Tempo Map y paneo `CC10`) renderizandolos con `OfflineScoreWavRenderer` / SoundFont / pool polifonico, y limita el bus final con `OfflineMasterLimiter`.

## Consecuencias
- **Positivas:**
  - `REC MASTER` graba audio autentico del bus maestro desde el grafo C11 sin buffers vacios y sin violar limites de capas (`ARCH-01`/`ARCH-07`).
  - Tomas de usuario grabadas a 22.05/44.1/48/96 kHz se integran con tono y duracion exactos en stems y mixdowns.
  - El mixdown del `media_vault` pasa de ser un sumador basico con recorte duro y clics de marcador a un motor offline fiel con remuestreo por pista, recorte no destructivo, sintesis MIDI instrumental y limitacion limpia.
- **Negativas / Riesgos:**
  - El anillo `master_capture_ring` anade ~512 KB de memoria estatica por instancia de `TunnerAudioEngine` (65536 * 2 floats), aceptable frente a la garantia de 1.36 s de holgura a 48 kHz sin overruns ni `malloc`.
  - El remuestreo `windowedSinc` de 16 taps incrementa el costo por muestra respecto a interpolacion lineal en ~8x; se mitiga ejecutando dentro de `Isolate.run` y manteniendo via rapida sin copia cuando `sourceRate == targetRate`.
