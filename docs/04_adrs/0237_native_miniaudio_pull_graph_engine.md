# ADR 0237: Motor de Audio Nativo Real-Time sobre miniaudio con Grafo Pull (Decision D-1)

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Relacionado con:** `A2-US-4.2`, Issue `#342`, Decision `D-1` de Auditoria Forense v2

## Contexto
La auditoria forense v2 (hallazgos `SYN-17`, `SYN-45`, `SYN-12`, `SYN-13`) documento la ausencia de un motor de audio en tiempo real en Tunner: toda salida audible dependia de `audioplayers` con buffers WAV completos, el patchbay transferia bloques por `Stream` de Dart con `notifyListeners`, y la cadena polifonica aplicaba doble saturacion no lineal (`x/(1+|x|)` y `tanh`). La seccion 9 de la auditoria planteo la decision D-1 entre tres opciones:
- (a) Continuar con `audioplayers`.
- (b) Construir un motor C propio sobre **miniaudio** enlazado via `dart:ffi`, pull-based, con mezcla por muestra, buses en punto flotante y limitador look-ahead en el master.
- (c) Adoptar un wrapper externo como `flutter_soloud`.

## Decision
Se adopta la opcion **(b)**: implementar un motor nativo en C11 (`native/engine/tunner_audio_engine.c`) sobre `miniaudio.h` (v0.11.21, licencia MIT-0) compilado mediante Dart Native Assets (`hook/build.dart`) para las cinco plataformas objetivo (Linux, Android, macOS, iOS, Windows).

El diseno establece:
1. Grafo pull determinista `fuentes -> pistas -> buses -> master` en punto flotante (`float` de 32 bits) sin saturacion en pistas ni buses.
2. Control en dB con rampas por muestra y paneo de potencia constante para evitar *zipper noise* y caidas de energia central.
3. Limitador *look-ahead* exclusivamente en la etapa Master.
4. Cola SPSC *lock-free* (`<stdatomic.h>`) de Dart hacia C y estructura de medidores en memoria compartida de C hacia Dart, con cero asignaciones dinamicas (`malloc`/`free`) en el callback de audio.
5. Funcion pura `tunner_engine_render_block` desacoplada del dispositivo fisico para pruebas deterministas en CI Linux headless.

## Consecuencias
- **Positivas:**
  - Un unico binario nativo embebido offline-first en las 5 plataformas, alineado con `AGENTS.md` seccion 3.1.
  - Control absoluto sobre latencia, determinismo, rampas por muestra, headroom en float y telemetria sin GC ni locks.
  - Posibilidad de validar bit-a-bit el grafo pull en CI headless sin hardware de audio.
- **Negativas / Riesgos:**
  - Requiere mantener codigo C11 multiplataforma y la cabecera de terceros `miniaudio.h` bajo `native/engine/third_party/`.
  - En Apple (macOS/iOS) exige `MA_NO_RUNTIME_LINKING` y enlazar los frameworks `CoreFoundation`, `CoreAudio` y `AudioToolbox` en `hook/build.dart`.
