# ADR 0242: Enrutamiento Nativo en Tiempo Real y Feature Flag useNativeAudioEngine

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Relacionado con:** `A2-US-4.7`, Issue `#347`, ADR `0237`, ADR `0239`

## Contexto
Con el motor pull `miniaudio` (`A2-US-4.2`) y el secuenciador sample-accurate (`A2-US-4.3`) operativos en C11, la aplicacion seguia enrutando las acciones interactivas de tiempo real (`AudioSynthesizerService.playNoteTone`, `playMetronomeClick`, `startDiapasonTone`, `startDroneLoop`, `playPcmWav` para notas SoundFont/teclado/SFX/timeline) a traves de `StudioAudioEngine` y `StudioAudioChannel` basados en `package:audioplayers` y `BytesSource`.

El uso de `BytesSource` en `audioplayers` genera archivos temporales en disco indexados por hash de 20 bits en cada reproduccion, introduce latencia de plataforma, colapsa la polifonia al compartir un unico reproductor por canal y dispara eventos de finalizacion espurios. Ademas, `lib/core/audio/` no puede importar `lib/features/audio_synthesizer/` sin violar las reglas de limites de Clean Architecture (`ARCH-01`).

Se evaluaron dos alternativas:
- (a) Eliminar inmediatamente `audioplayers` de todo el repositorio, rompiendo pruebas legacy de `StudioAudioChannel` e impidiendo un rollback rapido sin re-compilar.
- (b) Enrutar por defecto todas las rutas de tiempo real (notas, metronomo, diapason/dron, SFX y timeline) hacia `NativeAudioEngineFfi` y `NativeSequencerFfi` mediante `AudioSynthesizerService` y `NativeStudioAudioEngine` (en `features/audio_synthesizer/data/`), controlados por el feature flag `useNativeAudioEngine` (`true` por defecto en produccion cuando el binario nativo esta disponible) con fallback seguro a `MemoryAudioSynthesizerService` / `MemoryStudioAudioEngine` o `audioplayers` legacy unicamente si `useNativeAudioEngine` es `false` o el binario nativo no esta disponible.

## Decision
Se adopta la opcion **(b)**:
1. Extender `tunner_audio_engine` (`C11`) con un banco polifonico de 32 voces armonicas por frecuencia continua (`TUNNER_SOURCE_SYNTH_POLY`), disparo inmediato de woodblock en `tunner_sequencer` (`tunner_sequencer_trigger_click`), y un pool de 32 slots PCM en memoria compartida sin asignaciones en el callback de audio (`TUNNER_SOURCE_PCM_CLIPS`, `TUNNER_SOURCE_DRONE_CLIP`, `TUNNER_SOURCE_TIMELINE_CLIP`) decodificados en RAM mediante `OfflineWavDecoder`.
2. Implementar `NativeStudioAudioEngine` y `NativeStudioAudioChannel` dentro de `lib/features/audio_synthesizer/data/` cumpliendo `IStudioAudioEngine` e `IStudioAudioChannel` sin `audioplayers` ni `BytesSource`, preservando la direccion aciclica de dependencias (`features/audio_synthesizer -> core/audio`).
3. Incorporar el feature flag `useNativeAudioEngine` (valor por defecto `true` en produccion cuando `NativeAudioEngineFfi.isNativeAvailable` es verdadero) en `AudioSynthesizerService` y `StudioCompositionRoot`. Cuando `useNativeAudioEngine` es `false` (o `disablePlatformPlugin` es `true` en pruebas headless), el sistema opera mediante el fallback seguro (`MemoryAudioSynthesizerService` / `MemoryStudioAudioEngine` o `StudioAudioEngine` legacy).

## Consecuencias
- **Positivas:**
  - Cero archivos temporales creados en rutas de tiempo real y eliminacion del uso de `BytesSource` bajo configuracion por defecto.
  - Polifonia real simultanea de hasta 32 voces sintetizadas y 32 clips PCM sin colapso monofonico ni eventos `completion` espurios.
  - Unificacion total de notas, metronomo, diapason, dron, SFX y timeline dentro del grafo pull `miniaudio` y su limitador look-ahead Master.
  - Rollback inmediato mediante `useNativeAudioEngine: false` sin alterar la capa de dominio ni los ViewModels.
- **Negativas / Riesgos:**
  - Requiere mantener sincronizada la tabla de asignacion de pistas (`0..6`) entre `NativeStudioAudioEngine`, `AudioSynthesizerService` y `NativeSequencerFfi`.
  - La dependencia `audioplayers` permanece temporalmente en `pubspec.yaml` hasta completar el retiro de las rutas de archivo no-PCM y la historia `A2-US-4.8`.
