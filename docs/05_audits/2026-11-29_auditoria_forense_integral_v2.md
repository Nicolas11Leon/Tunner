# Auditoría Forense Integral v2 — Tunner (Estabilidad, Verdad Acústica y Preparación MCP-Compositor)

## Metadatos del Documento

- **ID del Documento:** `DOC-AUDIT-2026-002`
- **Título Oficial:** `Auditoría Forense Integral v2: 6 frentes paralelos, verificación empírica y estado de DOC-AUDIT-2026-001`
- **Estado:** `Review`
- **Fecha de Creación:** `2026-11-29`
- **Última Modificación:** `2026-11-29`
- **Fase Asociada:** `Global / Post-v1.0 Hardening`
- **Autor / Revisor Principal:** `Nicolas Leon / Claude (auditoría multi-agente)`
- **Plan derivado:** [PLAN-GLOBAL-AUDIT2-2026-001](../05_implementation_plans/plan_audit_v2_master_stability_truth_and_mcp_composer.md)

---

## 1. Resumen Ejecutivo

Se ejecutaron seis auditorías paralelas de solo lectura sobre `tunner/` (505 archivos Dart en `lib/`, ~207k LOC totales, 302 archivos de test, C nativo en `native/dsp/`). A diferencia de DOC-AUDIT-2026-001, esta auditoría **verificó empíricamente** los algoritmos: se alimentaron senoides sintéticas a los detectores de pitch, se renderizaron WAV con el sintetizador y se analizaron espectralmente, se hizo ida y vuelta MusicXML/MIDI/ABC con volcado hexadecimal, y se ejecutó el servidor MCP por stdio.

**Línea base del repositorio (commit `c6a89e4`):**
- `flutter analyze`: *No issues found*.
- `flutter test`: **1665 tests, todos en verde** (17 min 27 s).

**Conclusión central:** el linter y la suite están en verde, pero se documentan **253 hallazgos (11 S0, 69 S1, 101 S2, 66 S3)**. La suite valida estructuras y contratos, no la verdad acústica ni musical (alturas, ritmos, espectros, ortografía). Este es el hallazgo transversal más importante: sin una red de regresión acústica, cualquier corrección es frágil.

### 1.1 Hallazgos de mayor impacto

1. **Lag global de UI (S0).** `TunerViewModel` emite 4 `notifyListeners()` por hop de audio (~43 Hz) y hay 15 `context.watch<TunerViewModel>()` con un solo `select`. El shell de 2054 LOC y las 6 pestañas del `IndexedStack`, incluidas las ocultas, se reconstruyen ~170 veces por segundo. A eso se suman los strobes con `AnimationController.repeat()` en pestañas ocultas y la DFT de acordes en el isolate de UI (~70 M de llamadas trigonométricas por segundo).
2. **No hay motor de audio real-time (S0/S1).** Toda la salida pasa por `audioplayers` reproduciendo buffers WAV completos. El EQ, el compresor, los filtros y los medidores del master y del DJ no tocan el audio audible: `processMasterStereoSamples` no tiene llamadores en `lib/`. El metrónomo reescribe un archivo temporal en cada click, con un nombre de hash de 20 bits que nunca se borra.
3. **Instrumentos falsos (S0).** El "SoundFont" integrado son sumas de 3-7 senoides con nombres GM. El motor SF2 interpreta mal bucles, generadores, envolventes y bancos, así que un `.sf2` real tampoco sonaría correctamente. La exportación MCP ignora los instrumentos.
4. **Falta un núcleo de teoría musical (S0).** No existen tipos `SpelledPitch`, `Interval`, `Key`, `Scale` ni `ChordSymbol`. La altura es un `String` y hay 9 o más conversores nombre↔MIDI que dan resultados distintos entre sí. La ortografía en bemoles se destruye en import, transposición, escalas y acordes. La rejilla temporal entera de 1/16 impide tresillos, fusas y doble puntillo.
5. **Detección y transcripción (S1).** Error de octava sistemático en A7-C8. El analizador de acordes en vivo recibe 1024 muestras e identifica C mayor como C#dim. La transcripción trunca las notas a 16 semicorcheas y, en archivos de más de 15 s, analiza solo ~25 % del audio. La aceleración FFI es código muerto en todas las rutas de tiempo real.
6. **Funciones placebo.** La selección de motor DSP, FPS y precisión se persiste pero no la consume nadie. El LED "MOTOR DSP EN LÍNEA" es constante. "Comprobar Actualizaciones" responde sin comprobar. El DJ graba un groove sintético cuando el track se cargó por archivo, y el BPM, la duración y la waveform de los tracks reales son inventados.

### 1.2 Lo que está bien (verificado)

- La NSDF del McLeod Pitch Method es correcta: error ≤ 0,4 cents con senoides puras de 27,5 a 4186 Hz, a 44,1 y 48 kHz.
- Las fórmulas de cents, Hz y MIDI son correctas, y 7 de los 11 temperamentos coinciden con los valores canónicos.
- El metrónomo programa con `Stopwatch` compensado y no acumula deriva.
- El C nativo compila sin warnings con `-Wall -Wextra -Wpedantic -Wconversion`, y el `.so` versionado es idéntico al compilado desde la fuente.
- Las cabeceras WAV generadas son correctas.
- El DSL ya programa notas en el tiempo; el hallazgo "todo en t=0" de DOC-AUDIT-2026-001 está corregido.
- Todos los `TextEditingController`, `ScrollController` y `FocusNode` se liberan.
- La mitad de los hallazgos S0/S1 de DOC-AUDIT-2026-001 están corregidos (ver §8).

### 1.3 Escala de severidad

| Nivel | Definición |
|---|---|
| **S0** | Bloquea el uso real o el objetivo MCP-compositor; jank o congelamiento global; datos falsos presentados como reales en el núcleo. |
| **S1** | Resultado musical o acústico incorrecto, crash alcanzable, fuga de recursos. |
| **S2** | Fidelidad degradada, rendimiento local, notación o UX incorrecta. |
| **S3** | Menor, latente o cosmético. |

Las etiquetas `[V]` (verificado ejecutando), `[C]` (leído en código) y `[NV]` (sospecha no verificada) indican la calidad de la evidencia. Las rutas son relativas a `tunner/lib/` salvo que se indique otra cosa.

---

## 2. Frente A — UI, Lag y Ciclo de Vida

| ID | Sev | Ubicación | Evidencia | Impacto | Corrección |
|---|---|---|---|---|---|
| UI-01 | S0 | `features/tuner/presentation/tuner_viewmodel.dart:877-999` (notify en :885,:890,:898,:986) | 4 `notifyListeners()` síncronos por hop de audio (~43 Hz); 15 `watch` del VM completo, 1 solo `select` (`main.dart:96`) `[C]` | Jank global: todo consumidor se reconstruye a la frecuencia del audio; `telemetryListenable` queda inútil | Sacar `notifyListeners` de los callbacks de audio; publicar por `ValueNotifier` dedicados, agrupados por vsync |
| UI-02 | S0 | `features/navigation/presentation/main_app_shell.dart:1355,1358-1471,1697-1726` | `build` hace `watch` del VM; reconstruye ~70 shortcuts, `Actions`, secciones y el `IndexedStack` de 6 pestañas en cada notify `[C]` | ~43 rebuilds/s del shell (2054 LOC) y de `StudioDesktopAppShell` (1606 LOC); las pestañas ocultas también hacen layout | `select` por campo; mapas de shortcuts `static`/`late final`; cada pestaña con su propio `Selector` |
| UI-03 | S0 | `tuner_viewmodel.dart:893-897,1628-1647`; `polyphonic_multitone_detector.dart:58-74`; `chroma_vector_calculator.dart:13,40` | DFT de 45 notas × 4096 más croma de 88 bins por hop en el isolate de UI (~70 M de llamadas trigonométricas por segundo); `sampleRate: 44100.0` hardcodeado `[C]` | Congelamiento con el analizador de acordes activo | Mover al isolate DSP; FFT 4096 con mapeo a croma; Hann precalculado; sample rate real |
| UI-04 | S0 `[NV DevTools]` | `strobe_tuner_widget.dart:39-43,66-68`; `main_app_shell.dart:1697` | `AnimationController..repeat()` perpetuo con `setState` por vsync, incluso en pestañas ocultas (`IndexedStack` mantiene los tickers) | Rebuilds permanentes; CPU y batería en reposo | `TickerMode(enabled: i == current)`; parar en silencio; repintar con `repaint:` en lugar de `setState` |
| UI-05 | S1 | `main_app_shell.dart:289-301` | `didChangeDependencies` se ejecuta en cada notify: re-vincula el rack, crea adaptadores de terminal e inyecta datos vocales falsos (`List.filled(10, vm.frequency)`, amplitud fija `0.85`) `[C]` | Allocations a la frecuencia del audio; evaluación vocal falsa | Bind único con guarda `identical`; ring buffer real de f0 y RMS |
| UI-06 | S1 | `composition_notation_workspace_view.dart:1368,1573-1596`; `real_sheet_music_painter.dart:318-1010` | `liveCents` y `liveNote` están en `shouldRepaint`; `paint()` de ~690 LOC con `TextPainter` por glifo y sin `RepaintBoundary` `[C]` | La partitura completa se repinta con cada pitch | Capa estática cacheada como `Picture` más overlay dinámico; caché de `TextPainter` |
| UI-07 | S1 | `spectral_comparator_modal.dart:63-73`; `spectral_comparator_painter.dart:270-277` | `compareTakes` en el builder; el resultado no define `==` y `shouldRepaint` siempre da true | CPU continua durante la reproducción | Memorizar por par de tomas; calcular en un Isolate |
| UI-08 | S1 | `studio_customizations_modal.dart:105-135,247-258`; `tuner_viewmodel.dart:220-222,654-656,2725-2727` | El motor DSP (Tartini/MPM/YIN), los FPS y la precisión en cents solo se persisten; grep sin consumidores `[C]` | Función placebo con el mensaje "Configuración aplicada" | Conectarlos de verdad u ocultarlos como "no disponible" |
| UI-09 | S2 | `studio_desktop_app_shell.dart:119,761,777,931-937,1543,1549` | LED de motor `const` activo; fallback de latencia "256 • 5.3 ms"; "Comprobar Actualizaciones" falso | Telemetría falsa | Enlazar con el estado real; quitar el ítem de actualizaciones (offline-first) |
| UI-10 | S2 | `main_app_shell.dart:1643-1650,1797-1804`; `studio_command_catalog_builder.dart:303-310` | `savePersistedState()` sin `await`; el éxito se muestra de inmediato | Errores tragados | `await` + try/catch + `mounted` |
| UI-11 | S2 | `pedagogical_report_modal.dart:70,374`; `tuner_viewmodel.dart:2961` | PDF síncrono en el hilo de UI; el modal de formulario hace `watch` del VM completo | Jank al exportar | `Isolate.run`; `select` |
| UI-12 | S2 | `dj_console_view_model.dart:317-400`; `dj_hardware_console_painter.dart:717` | `Timer.periodic(33ms)` avanza 33 ms fijos; `mixBuffers` en UI; `shouldRepaint` siempre true | Deriva entre audio y jog wheel; repintado completo | `Ticker` con tiempo real; mezcla en isolate; snapshot de controles |
| UI-13 | S2 | `pitch_detector_service.dart:91`; `modular_rack_viewmodel.dart:269-278` | `List<double>.from(4096)` por hop; el rack recalcula el RMS del PCM crudo en UI | Presión de GC | `TransferableTypedData`; RMS calculado en el worker |
| UI-14 | S2 | `harmonic_beat_gauge.dart:116,131-153` | NaN sin guarda llega al painter; la fase de animación salta cada segundo | Glitch visual | `isFinite`; fase acumulada |
| UI-15 | S2 | 11 modales/pantallas con `watch` del VM completo: `harmonic_drone_modal.dart:29`, `score_editor_modal.dart:156`, `vocal_autotune_modal.dart:65`, `guided_lessons_modal.dart:30`, `temperament_selector_modal.dart:26`, `concert_pitch_selector_modal.dart:22`, `learner_profile_selector_modal.dart:26`, `practice_recording_player_modal.dart:28`, `practice_recorder_dock.dart:51`, `home_dashboard_screen.dart:79`, `tuner_screen.dart:67` | Rebuild por frame de audio | Jank | `Selector` / `context.select` |
| UI-16 | S2 | `practice_recorder_dock.dart:59-67` | Inicia y detiene el `AnimationController` dentro de `build()` | Efecto secundario en build | `didUpdateWidget` |
| UI-17 | S1 `[NV]` | `tuner_viewmodel.dart:771-772` | `measures[_currentMeasureIndex]` sin guarda con 0 compases | `RangeError` en el workspace de composición | Guarda de rango |
| UI-18 | S3 | `score_editor_modal.dart:92,112,220,225,480-484` | `clamp(0,totalTicks-1)`; `divisions: totalTicks-1` | Assert si `totalTicks ≤ 1` | `max(1,…)` |
| UI-19 | S3 | `pitch_contour_blob_strip_widget.dart:56,68-93,402-408` | Ingesta en `didUpdateWidget`; `shouldRepaint` compara la longitud | Contorno congelado | Ingesta por timestamp; contador de versión |
| UI-20 | S3 | `tuner_viewmodel.dart:2507` | `TunerAcousticTelemetry` sin `==`, recreada 4 veces por hop | Rebuilds redundantes | `==` o una sola publicación por hop |
| UI-21 | S3 `[NV]` | `studio_desktop_app_shell.dart:175,1363` | Sidebar `clamp(180,520)` más un inspector de 280: a 900 px quedan ~94 px de viewport | Overflows en ventanas estrechas | Limitar por `constraints.maxWidth` |
| UI-22 | S3 | `studio_audio_device_matrix_service.dart:516-519` | Timer de VU a 30 Hz perpetuo | Despertares de CPU | Activarlo solo con señal |
| UI-23 | S3 | `features/customization/presentation/*` | Solo usa la paleta legacy `TunnerThemePalette` | Inconsistencia visual | Migrar a `StudioDesignTokens` |

**God classes de más de 700 LOC:** pasaron de 19 a **50** (34 fuera de MCP y 16 módulos MCP). Las principales son `tuner_viewmodel` (3212), `main_app_shell` (2054), `composition_notation_workspace_view` (1948), `dj_studio_workstation_view` (1803), `studio_desktop_app_shell` (1606), `song_decomposer_modal` (1525), `dj_console_view_model` (1501) y `notation_editor_mcp_module` (1863).

---

## 3. Frente B — Audio en Tiempo Real, DSP y Detección de Pitch

| ID | Sev | Ubicación | Evidencia | Impacto | Corrección |
|---|---|---|---|---|---|
| DSP-01 | S1 | `features/tuner/domain/mcleod_pitch_method.dart:273-293` | `[V]` A7 3520 Hz → 1761 Hz (−1198,9 c) y C8 → 2095 Hz con cualquier espectro armónico. La NSDF en lag entero da 0,895 frente al umbral de 0,898 | El afinador y la transcripción caen una octava en A7-C8 | Peak-picking sobre la altura interpolada parabólicamente |
| DSP-02 | S2 | `mcleod_pitch_method.dart:299-316` | `[V]` E7: −5,6 a −9,1 c; 1500-2093 Hz: +0,8 a +1,5 c con armónicos | Imprecisión por encima de 2 kHz | Interpolación sinc o refinamiento espectral (QIFFT) |
| DSP-03 | S1 | `pitch_detector_service.dart:116,170,208`; `mcleod:153-170` | `[V]` Ventana de 4096 y hop de 1024; NSDF O(N·L) de 7,2 M MAC = 6,6 ms (AOT x86). Latencia efectiva ≥ 75 ms frente al objetivo de < 10 ms. Sin política de descarte | Lag; en móvil la cola del ReceivePort crece sin límite `[NV móvil]` | NSDF por FFT (Wiener-Khinchin); ventana adaptativa al instrumento; hop de 256-512; procesar solo el último bloque si hay backlog |
| DSP-04 | S2 | `docs/spikes/001_dsp_isolate_and_pitch_benchmarks.md` | El spike documenta 1024/512, pero el código usa 4096/1024; no contiene benchmarks | Incumple AGENTS.md §5.2 | Rehacer el spike con mediciones por plataforma |
| DSP-05 | S1 | `core/audio/infrastructure/ffi/*`; `studio_master_dsp_chain.dart` | `[C]` `McleodPitchMethod` nunca recibe `bridge:`; `processMasterBlock`, `mixChannels` y `computeCorrelations` no tienen llamadores; iOS y macOS no tienen build nativo | La aceleración FFI es código muerto | Crear el bridge dentro del isolate; buffers nativos persistentes; native assets (`hook/build.dart`) para todas las plataformas |
| DSP-06 | S3 | `native/dsp/tunner_dsp.c:44-70` | `-O3` sin reassociation: la reducción en double no vectoriza | Las afirmaciones SIMD no se sostienen | NSDF por FFT en C (pffft/kissfft) |
| DSP-07 | S1 | `pitch_detector_service.dart:227`; `tuner_viewmodel.dart:894-897,1628-1640` | `[V]` Con 1024 muestras: C-E-G → **C#dim**; A-C-E → **Gsus2**. Con 4096 salen correctos. C mayor a 48 kHz → Bmaj7 | Acorde incorrecto casi siempre | Ventana de ≥ 4096 en el isolate DSP; DFT única; sample rate real |
| DSP-08 | S1 | `transcription/domain/live_transcription_engine.dart:14-23` | `[V]` Una nota de 4 s (32 semicorcheas) se cuantiza a 16: se pierde un compás y todo lo posterior se adelanta | Partitura rítmicamente corrupta | Dividir en figuras ligadas; cuantizar onsets absolutos |
| DSP-09 | S1 | `audio_to_score_transcription_engine.dart:19,125-132` | `[V]` `maxAnalysisFrames=480`: para 3 min el hop es de 375 ms y ~75 % del audio no se analiza; negras alternadas salen como `6,3,3,4,2` | Transcripción inútil en archivos de más de 15 s | Hop fijo de 512 en un Isolate por bloques |
| DSP-10 | S2 | `audio_to_score_transcription_engine.dart:169-176,590-592` | `[V]` El diezmado es un promedio en caja: A7 → A6 y C8 → "Re5" | Notas agudas mal transcritas | FIR pasa-bajos real o no diezmar |
| DSP-11 | S2 | `audio_to_score…:181,554,584`; `live_transcription_engine.dart:126`; `tuner_viewmodel.dart:1105` | Segundos→ticks asume negra = bpm e ignora el denominador; el metrónomo usa `16/denominador` | Duraciones a 2x o 0,5x en 6/8 y 2/2 | Función única `msPerSubTick(bpm, den)` en el dominio |
| DSP-12 | S2 | `metronome_service.dart:66-78`; `tuner_viewmodel.dart:1013-1016,1130` | En 6/8, "60 bpm" da un click cada 1,5 s | Tempo 3x más lento en compases compuestos | Unidad de pulso explícita (negra con puntillo) |
| DSP-13 | S1 | `audio_synthesizer_service.dart:104-112`; `studio_audio_channel.dart:125-151`; audioplayers 6.7.1 `audioplayer.dart:436-443` | Cada click hace ~8 llamadas a plataforma más `hashAll` y escritura de un archivo temporal (iOS, macOS, Linux) | Jitter del metrónomo de decenas de ms `[NV magnitud]` | Mezclar el click a nivel de muestra en un motor nativo (ver SYN-17) |
| DSP-14 | S3 | `tuner_viewmodel.dart:1904-1923` | `updateBpm` detiene y relanza el isolate | Salto de fase rítmica | Enviar el intervalo por `SendPort` |
| DSP-15 | S3 | `tap_tempo_engine.dart`; `metronome_service.dart:22` | El BPM `double` se trunca a `int` | Se pierde resolución | Aceptar `double` |
| DSP-16 | S2 | `instrument_acoustic_filter.dart:25-27,117-122` | `[V]` A0 a −10 c o C8 a +10 c se descartan | No se puede afinar un A0 o C8 desafinado | Margen de ±1 semitono |
| DSP-17 | S3 | `pitch_detector_service.dart:193-197` | `[V]` Con bloques de 1500 muestras se insertan 72 ceros en la ventana | Nota espuria al arrancar | Corregir el desplazamiento de la ventana deslizante |
| DSP-18 | S2 | `studio_audio_input_engine.dart:145-152`; `pitch_detector_service.dart:310-313` | Con el permiso denegado, `startCapture` retorna en silencio y `_isRecording=true` | El afinador "graba" sin señal ni aviso | Propagar el error; matar el isolate |
| DSP-19 | S2 | `pitch_detector_service.dart:67-70` | `Isolate.spawn` sin `onError`/`onExit`; `stopRecording` durante el await deja `startRecording` colgado | Congelamiento silencioso | Error listener, timeout, completar el completer con error |
| DSP-20 | S2 | `studio_audio_input_engine.dart:186-198`; `audio_pcm_frame.dart:26-62` | Decodificación duplicada; `AudioRingBuffer` que nadie lee | Trabajo inútil en UI | `TransferableTypedData` directo al worker |
| DSP-21 | S2 | `pitch_detector_service.dart:90-94,227-240`; `mcleod` | Copias de `List<double>` y allocations por hop (`energyPrefix`, `nsdf`, `peaks`) | GC; memoria no determinista (DoD §2.2) | Buffers preasignados; un solo mensaje por hop |
| DSP-22 | S2 | `harmonic_spectrogram_modal.dart:22-35`; `polyphonic_live_voicing_widget.dart:322-329` | DFT en `build()` con `matrix.sampleRate`, mientras la captura siempre es a 44,1 kHz | Espectro erróneo a 48/96 kHz | Propagar el sample rate real de captura |
| DSP-23 | S2 | `audio_to_score…:183,580` | `fromFrequency` sin `a4Ref`; con A=415 todas las notas salen un semitono abajo | Transcripción barroca transpuesta | Propagar `a4Ref` |
| DSP-24 | S2 | `live_transcription_engine.dart:111-119,152-161` | El `dt` se asigna al frame entrante y no al estado previo | Notas alargadas y silencios acortados `[C]` | Asignar el `dt` al estado previo |
| DSP-25 | S2 | `vocal_autotune/domain/td_psola_pitch_shifter.dart:93-100` | `[V]` A 220 y 440 Hz, con desplazamientos de ±1-3 st, el resultado tiene periodicidad de 87-117 Hz | Warble o subarmónicos en voz media | No mezclar con la señal seca; marcas de análisis fraccionales; pitch por grano |
| DSP-26 | S3 | `temperament_engine.dart:74` | Werckmeister III: B = −9,78 c; el valor canónico es −7,82 c | 1,96 c de error | Corregir el valor |
| DSP-27 | S3 `[NV]` | `temperament_engine.dart:97-103` | "Werckmeister IV (Septenarius)" mezcla IV y VI | Temperamento incorrecto | Contrastar con la fuente primaria y documentarla |
| DSP-28 | S3 | `tuner_viewmodel.dart:185`; `offline_pitch_contour_analyzer.dart` | Default de `anchorA4` inconsistente: 11,73 c de diferencia entre vivo y offline | Reportes que no coinciden con el afinador | Un único default explícito |
| DSP-29 | S3 | `mcleod_pitch_method.dart:196-211`; `pitch_detector_service:253-257` | Con DC de 0,4: `pitched=false`; NaN llega a la UI como `rms` | Fallos de detección | Restar la media de la ventana; sanear con `isFinite` |
| DSP-30 | S3 | `signal_conditioning_filter.dart:9,53-58` | Polo del DC blocker fijo para 44,1 kHz; el comentario dice "tanh" y el código usa atan | Constante no derivada (AGENTS §5.3) | `R = 1 − 2π·fc/fs` |
| DSP-31 | S3 | `audio_to_score…:303-305` | Sin padding de chunk impar; `chunkSize=0` corta el parseo | WAV con LIST/INFO → basura | Padding RIFF; error si falta `data` |
| DSP-32 | S3 | `studio_audio_device_matrix_service.dart:516-519`; `memory_studio_audio_input_engine.dart:82` | Timer de 33 ms perpetuo; tuplas por muestra | CPU y batería en reposo | Activar por señal; procesar in-place |
| DSP-33 | S3 | `offline_pitch_contour_analyzer.dart` | Timestamp en el inicio de la ventana en vez del centro | 46 ms de desfase | `(offset + N/2)/sr` |
| DSP-34 | S3 | `pitch_detector_service.dart:112,307`; `tuner_viewmodel.dart:1836` | `[V]` Se asume el sample rate solicitado: 48 kHz analizado como 44,1 kHz da −146,7 c | Nota incorrecta según la plataforma | Leer o validar el rate efectivo |

---

## 4. Frente C — Síntesis, Render, Mezcla, Ruteo y Grabación

| ID | Sev | Ubicación | Evidencia | Impacto | Corrección |
|---|---|---|---|---|---|
| SYN-01 | S0 | `mcp/modules/synth_drone_mcp_module.dart:883-890` | `exportStemsAndMidi(mixerConsole: defaultSetup())` sin SF2, patches ni pool | El LLM no puede elegir instrumentos: siempre senoides y 3 pistas fijas | Tool multipista `tracks[{patch,bank,pan,volume,notes}]` con `MixerAudioRenderer` |
| SYN-02 | S0 | `audio_synthesizer/domain/sf2/tunner_acoustic_soundfont_bank.dart:117-298` | "Piano", "Violín", "Cello", "Guitarra" y "Bajo" son 3-7 senoides con ADSR | Instrumentos falsos presentados como SoundFont | Empaquetar un SF2 GM libre (GeneralUser GS / FluidR3, verificar licencia) o renombrar como "Procedural" |
| SYN-03 | S0 | `tunner_acoustic_soundfont_bank.dart:60-62` | `[V]` Bucle de 40-90 % sin alinear: salto de 33235 LSB en el piano | Click a escala completa en cada vuelta de bucle | Bucles de N periodos exactos más crossfade |
| SYN-04 | S1 | `tunner_acoustic_soundfont_bank.dart:52-55,132-203` | `[V]` La fase se envuelve y luego se multiplica por un factor no entero: piano C7 con −13,8 dB no armónicos | Zumbido | Fase acumulada por parcial |
| SYN-05 | S1 | `sf2/sf2_models.dart:254` | El bucle se decide con `sampleType` en vez del generador 54 `sampleModes` | Con SF2 reales: estéreo sin bucle, mono con bucle indebido | Usar el gen 54 |
| SYN-06 | S1 | `sf2/sf2_wavetable_oscillator.dart:59-96` | `[V]` Salto de 0,508 por muestra en el note-off; las notas cortas siguen subiendo | Click en cada note-off | Envolvente con estado; curvas exponenciales en dB |
| SYN-07 | S1 | `offline_score_wav_renderer.dart:311-334`; `soundfont_synthesizer_service.dart:116-153` | Los generadores del preset sobrescriben en vez de sumarse; defaults fuera de la especificación (sustain 0,40) | Timbre y nivel incorrectos con cualquier SF2 | Semántica aditiva y defaults de la especificación SF2 2.04 |
| SYN-08 | S1 | `sf2_wavetable_oscillator.dart:116-121` | Ignora root override, coarse/fine tune, scale tuning, offsets, atenuación, paneo y filtro | Tono y niveles incorrectos | Implementar los generadores 0-4, 8-9, 12, 17, 45, 48, 50-52, 56 y 58 |
| SYN-09 | S1 | `sf2_models.dart:325-331`; `offline_score_wav_renderer.dart:267` | `[V]` Trompeta y banco 128 resuelven a "Grand Piano" | Sin percusión GM; sustitución silenciosa | Parámetro `bank`, modo estricto, error MCP |
| SYN-10 | S1 | `offline_score_wav_renderer.dart:274-301` | Solo usa la primera zona; ignora capas y pares L/R; `sampleId ?? 0` | Capas perdidas; muestra equivocada | Iterar todas las zonas; render estéreo |
| SYN-11 | S1 | `polyphonic/polyphonic_synth_voice.dart:101-107` | `[V]` Sierra naive en C7 con −13 dB de aliasing | Aliasing en agudos | PolyBLEP o tablas por octava |
| SYN-12 | S1 | `stem_audio_synthesizer.dart:392-453`; `offline_score_wav_renderer.dart:229-252` | `[V]` tanh sobre toda la señal y voces sumadas sin normalizar; acorde con pico de 32605 | Distorsión en acordes | Ganancia ≈ 1/√N; bus en float; limitador con look-ahead solo en el master |
| SYN-13 | S1 | `polyphonic_voice_pool.dart:250-251`; `offline_score_wav_renderer.dart:418` | Doble saturación: x/(1+\|x\|) y tanh | THD incluso a nivel nominal | Quitar la saturación del pool |
| SYN-14 | S1 | `stem_audio_synthesizer.dart:323-331,518-535,549-565` | Las pistas desde la tercera son la melodía ×1,5/×0,5/×2; el paneo está fijado en código | Instrumentos falsos; quintas paralelas fuera de tonalidad; `track.pan` ignorado | Cada pista desde su propio contenido; paneo de potencia constante |
| SYN-15 | S1 | `stem_audio_synthesizer.dart:153-163`; `score_tree.dart:29` | Click de metrónomo a negra en compases de denominador ≠ 4 | En 6/8, 6 clicks de negra (se desborda al compás siguiente) | `ticks = 16/den`; agrupar los compuestos |
| SYN-16 | S1 | `stem_audio_synthesizer.dart:629-649`; `score_editor_controller.dart:574-581` | La toma grabada nunca se pasa al export | La toma del usuario no se exporta | Decodificar con `OfflineWavDecoder` y remuestrear |
| SYN-17 | S1 | `core/audio/infrastructure/studio_audio_device_matrix_service.dart:424-513` | `processMasterStereoSamples` sin llamadores en `lib/` `[C]` | REC master = WAV vacío de 44 bytes; EQ, compresor y medidores son cosméticos | Motor de audio nativo pull-based (ver §9, decisión D-1) |
| SYN-18 | S1 | audioplayers `audioplayer.dart:436-449`, usado en `studio_audio_channel.dart:151,181` | `BytesSource` se escribe como archivo temporal con hash de 20 bits y nunca se borra; doble `setSource` | Fuga de disco; colisión (~1200 archivos) que reproduce otro audio; `hashAll` de MB en UI | Archivos propios con UUID y LRU, o motor nativo |
| SYN-19 | S1 | `audio_synthesizer_service.dart:104-112` | ~8 llamadas a plataforma por click (= DSP-13) | Jitter | Click precargado o mezclado por muestra |
| SYN-20 | S1 | `dj_console_view_model.dart:172-176,378` | EQ, kill, filtro, delay y stems del DJ solo afectan a la grabación | Las perillas no cambian lo que se oye | Motor propio o etiqueta "solo grabación" |
| SYN-21 | S1 | `dj_console_view_model.dart:193-218,343-376` | El VU y la grabación usan `generateDemoGroove` cuando el track se cargó por archivo | Medidores falsos; mezcla grabada sintética | Decodificar el archivo real |
| SYN-22 | S1 | `dj_console_view_model.dart:1170-1199` | Carga real con BPM 124, duración 180000 ms y waveform sintética fijos | Datos inventados | Decodificar y usar `loadTrackWithBeatTrackingAsync` |
| SYN-23 | S1 | `rack_unit_card.dart:634`; `tool_search_modal.dart:156`; `dj_studio_workstation_view.dart:71` | `DjConsoleViewModel()` sin dependencias → `MemoryDjDeckAudioPlayer` | DJ mudo mientras la UI muestra reproducción | Usar siempre `root.createDjConsoleViewModel()` |
| SYN-24 | S1 | `dj_console/domain/bpm_beat_tracker_engine.dart:87-105` | `[V]` 128 → 63,80 (octava); 124 → 123,05 | Beatmatch erróneo | Normalizar por `(N−lag)`; interpolación; tempograma con prior |
| SYN-25 | S1 | `dj_audio_processor.dart:193-289,880-955` | `[V]` Estado de los filtros reiniciado en cada bloque: saltos de 0,22 y 0,43 | Clicks a 30-43 Hz con EQ o filtro activos | Estado persistente por deck |
| SYN-26 | S1 | `media_vault/data/universal_media_io_service.dart:243-282` | El mixdown ignora `sampleRate` y `durationMs`; MIDI → click de 440 Hz; recorte duro | Assets a 48 kHz más graves y lentos; MIDI mudo | Remuestrear; recortar; renderizar MIDI; limitador |
| SYN-27 | S2 | `media_vault_viewmodel.dart:180-200,286-323` | Re-render completo del timeline en UI en cada play o seek; mono; playhead con Timer | Lag; desfase | Isolate con caché; canal dedicado; playhead desde el player |
| SYN-28 | S2 | `studio_audio_channel.dart:190`; `dj_console_view_model.dart:528,1274` | Velocidad 0,5-2,0 sin time-stretch | Pitch y tempo acoplados | WSOLA o phase vocoder, o Rubber Band/SoundTouch por FFI |
| SYN-29 | S2 | `dj_console_view_model.dart:317-334` | Posición avanzada por Timer; bucles por seek con jitter de ±33 ms | Bucles fuera del beat | Posición del player; bucles sample-accurate |
| SYN-30 | S2 | `dj_deck_audio_service.dart:96-102` | `loop: true` para todo track | El track se repite al terminar | `loop:false` por defecto |
| SYN-31 | S2 | `dj_deck_audio_service.dart:157-200` | Envolventes del demo groove reiniciadas en seco | Clicks | Ataque y fase por nota |
| SYN-32 | S2 | `dj_audio_processor.dart:878-955` | La "separación de 4 stems" son 2 crossovers de 1 polo | Mock presentado como separación real | Renombrar o usar un modelo ONNX local |
| SYN-33 | S2 | `dj_console_headless_controller.dart:430-434,476-500` | Remuestreo lineal; ganancias sin rampa | Aliasing y zipper noise | Sinc con ventana; rampas por muestra |
| SYN-34 | S2 | `offline_score_wav_renderer.dart:46-81` | `isTied` ignorado; velocity fija en 100 | Ligaduras re-atacadas; sin dinámica | Fusionar ligaduras; dinámicas |
| SYN-35 | S2 | `sf2_wavetable_oscillator.dart:121,146` | Hermite sin antialias; velocity lineal | Aliasing al transponer hacia arriba | Zona más cercana; curva de la especificación |
| SYN-36 | S2 | `sf2_parser.dart:139-146`; `soundfont_synthesizer_service.dart:33-36` | `getInt16` muestra a muestra, síncrono | Un SF2 de 140 MB bloquea la UI o el MCP | `Int16List.view` + `Isolate.run` |
| SYN-37 | S2 | `polyphonic_voice_pool.dart`; `offline_score_wav_renderer.dart:361-362,423` | El render offline hace `panic()` y cambia el sample rate del pool compartido | Cortes de notas en vivo al exportar | Pool dedicado por render |
| SYN-38 | S2 | `audio_synthesizer_service.dart:165-207` | Un único `_noteChannel` para notas, WAV, SFX, timeline y audición | Teclado monofónico | Mezcla de voces en un solo stream |
| SYN-39 | S2 `[NV]` | `dj_console_view_model.dart:1482`; `studio_composition_root.dart:178-181` | El `dispose` del DJ libera el synth compartido | Cerrar el DJ detiene el metrónomo y el dron | No liberar dependencias inyectadas |
| SYN-40 | S2 | `practice_recorder/data/audio_playback_service.dart:52-58` | `onPlayerComplete` inferido de forma espuria | Eventos falsos | Usar el evento nativo |
| SYN-41 | S2 | `mixer/domain/mixer_audio_renderer.dart:185-192,277-296` | Downmix mono de los stems; remuestreo lineal | Se pierde el estéreo | `channelSamples`; sinc |
| SYN-42 | S2 `[NV]` | `core/audio/domain/reverb/schroeder_reverb_engine.dart:12-13,117-121` | 4 combs y sin guarda de denormales | Reverb metálica | 8 combs + 4 all-pass |
| SYN-43 | S2 | `reverb/ir_convolution_processor.dart:28-35` | Convolución directa O(N·M) (~1,2e10 MAC) | Minutos de bloqueo | Convolución particionada por FFT |
| SYN-44 | S2 | `spatial/binaural_panner_engine.dart:200-235` | El "HRTF" es ITD + ILD de 1 polo; `Float32List(2)` por muestra | Etiqueta engañosa; GC | Renombrar o usar HRIR (SOFA) |
| SYN-45 | S2 | `core/channels/domain/studio_patchbay_routing_service.dart:283-320` | Buffers completos en `Map` y `notifyListeners` por paquete | No es un grafo real-time | Grafo pull-based en el motor |
| SYN-46 | S2 | `studio_audio_device_matrix_service.dart:517-555` | Timer de "simulación" de VU alimentado por datos que nunca llegan | Medidores falsos | Eliminarlo o alimentarlo con señal real |
| SYN-47 | S3 | `pcm_wav_synthesizer.dart:145-148` | `[V]` 415,3 Hz con ciclos no enteros en el bucle | Click cada 2 s | Bucle de periodo exacto |
| SYN-48 | S3 | `pcm_wav_synthesizer.dart:232-234`; `stem_audio_synthesizer.dart:126-128` | Armónicos sin guarda de Nyquist | Aliasing por encima de 7 kHz | Guarda de Nyquist |
| SYN-49 | S3 | `stem_audio_synthesizer.dart:352-367` | Attack y release sin `min` | Click en notas cortas | `min(attack, release)` |
| SYN-50 | S3 | `harmonic_drone_synthesizer.dart:195-203` | Crossfade lineal | Bache de −6 dB cada 2 s | Crossfade de potencia constante |
| SYN-51 | S3 | `mixer_audio_renderer.dart:254-256` | Escala asimétrica | DC mínimo | ×32767 con dither TPDF |
| SYN-52 | S3 | `studio_master_biquad_filter.dart:189-191` | El bypass no actualiza el estado | Click al salir del bypass | Crossfade |
| SYN-53 | S3 | `tunner_acoustic_soundfont_bank.dart:300-301` | `[V]` `Int16List.view` sobre la capacidad del builder (1048576 vs 590940) | Memoria desperdiciada | Vista con offset y longitud |
| SYN-54 | S3 | `studio_audio_channel.dart`; `audio_playback_service.dart:28-41,213-215` | `ownsEngine` es verdadero sobre el singleton | Liberación de canales globales `[latente]` | `ownsEngine` solo con `isolated()` |
| SYN-55 | S3 | `media_vault/domain/wav_pcm_codec.dart:133` | Solo 16 bits; 6 o más codecs WAV duplicados | Rechaza WAV de 24 bits o float | Unificar en `OfflineWavDecoder` |
| SYN-56 | S3 | `mixer_track_entity.dart:6` | Fader lineal 0-1 | Poco usable | Fader en dB |

---

## 5. Frente D — Dominio Musical, Notación y Formatos

| ID | Sev | Ubicación | Evidencia | Impacto | Corrección |
|---|---|---|---|---|---|
| TH-01 | S0 | (ausente en `lib/`) | No existen `Interval`, `Scale`, `Key`, `SpelledPitch`, `ChordSymbol` ni números romanos | El LLM no puede pedir "Bb mayor, II-V-I, drop-2" con ortografía correcta | Núcleo `lib/core/domain/theory/` con deletreo diatónico (ver plan, Fase 2) |
| TH-02 | S0 | `sheet_music/domain/score_tree.dart:29,48-49` | `[V]` `totalTicks = num*(16~/den)`; 4/32 = 0 ticks | Sin tresillos, fusas, doble puntillo ni swing | Duración racional o PPQ 960 + `TupletRatio` |
| TH-03 | S0 | `score_tree.dart:50` | `noteName: String` libre | Raíz de las incoherencias entre módulos | `SpelledPitch` tipado |
| TH-04 | S1 | `universal_importer/data/musicxml_score_parser.dart:382-419` | `[V]` Sib4 / Mib5 / Dob5 → La#4 / Re#5 / Si4 | Ortografía en bemoles destruida | Mapear `step`/`alter` directo |
| TH-05 | S1 | `universal_importer/domain/canonical_musicxml_exporter.dart:260-275` | Solo emite `<tie type="start"/>` | Ligaduras colgantes en MuseScore/Dorico | Emitir `stop` |
| TH-06 | S1 | `musicxml_score_parser.dart:94-106` | `[V]` Ignora `<transpose>` | Partes transpositoras desplazadas | Altura de concierto |
| TH-07 | S1 | `musicxml_score_parser.dart:120,161` | `[V]` Tresillo → deriva acumulativa (R@7 en vez de @4) | Ritmo corrupto | Rejilla racional + `<time-modification>` |
| TH-08 | S2 | `canonical_musicxml_exporter.dart:165-196` | `[V]` Notas solapadas desplazadas | Tiempos alterados | Voces o `<backup>` |
| TH-09 | S2 | `canonical_musicxml_exporter.dart:105-107,236-256` | Orden de hijos inválido según el XSD; `<direction>` sin `direction-type` | Importadores estrictos lo rechazan | Reordenar los hijos |
| TH-10 | S2 | `canonical_musicxml_exporter.dart:265,282-288` | `[V]` 5 ticks → `quarter` sin puntillo | Figura incorrecta | Partición métrica con ligaduras |
| TH-11 | S2 | `canonical_musicxml_exporter.dart:244-256` | Alteraciones sin estado por compás ni becuadro | Notación incorrecta | Algoritmo de alteraciones |
| TH-12 | S2 | `canonical_musicxml_exporter.dart:58-63,89-103` | Clave de Sol fija; una sola parte; sin `midi-instrument` | Bajo y chelo exportados en Sol | Clave e instrumento por parte |
| TH-13 | S2 | `musicxml_score_parser.dart:366-370` | 3/32 → 3/4 | Compás cambiado en silencio | Rejilla racional |
| TH-14 | S3 | `musicxml_score_parser.dart:322-341` | Primer `<sound>` sin tempo; `<mode>` ignorado | Tempo y modo perdidos | Mapa de tempo |
| TH-15 | S1 | `universal_importer/domain/canonical_midi_exporter.dart:288-299` | `[V]` `sort` inestable: note-on antes del tempo y del program change | La primera nota suena con el programa por defecto | Desempate por prioridad + índice |
| TH-16 | S1 | `canonical_midi_exporter.dart:260-278` | `[V]` `isTied` ignorado | Ligaduras re-articuladas | Fusionar cadenas ligadas |
| TH-17 | S2 | `canonical_midi_exporter.dart:388-390` | `[V]` "H4" o "xyz" → C4 | Notas erróneas silenciosas | Error explícito |
| TH-18 | S3 | `canonical_midi_exporter.dart:241-244,272,301` | Velocity fija 96; modo siempre mayor; EOT prematuro | Sin dinámica ni tonalidad menor | Velocity, modo y EOT de compás |
| TH-19 | S1 | `universal_importer/data/midi_score_parser.dart:115-120` | `[V]` 120→60 bpm resulta en 60 global | Mapa de tempo destruido | Tempo map |
| TH-20 | S1 | `midi_score_parser.dart:77,158-161` | `[V]` Notas indexadas solo por pitch: se pierde una nota entre canales | Pérdida de notas | Indexar por (canal, pitch) con FIFO |
| TH-21 | S1 | `midi_score_parser.dart:191-197,310-314` | `[V]` Todo va a voz 1 / pentagrama 1; el canal 10 se importa como alturas | Multipista colapsado; batería como notas | Una parte por pista; percusión aparte |
| TH-22 | S1 | `midi_score_parser.dart:280-281,305-307` | `[V]` La cola en la barra se pierde sin ligadura | Duraciones truncadas | Ligadura al compás siguiente |
| TH-23 | S1 | `midi_score_parser.dart:121-145,345` | Meta 0x59 ignorado; todo en sostenidos | Armadura perdida | Leer 0x59; deletrear por tonalidad |
| TH-24 | S2 | `midi_score_parser.dart:280-305` | `[V]` Tresillos destruidos | Ritmo corrupto | Cuantización con tresillos |
| TH-25 | S3 | `midi_score_parser.dart:113,349` | `[V]` Mojibake UTF-8; octavas limitadas a 0..8 | Nombres y extremos rotos | `utf8.decode`; octavas −1..9 |
| TH-26 | S1 | `canonical_abc_exporter.dart:233-246` | `[V]` Si4 natural en F → reimporta Sib4 | La altura cambia en la ida y vuelta | Emitir `=` |
| TH-27 | S2 | `abc_score_parser.dart:257-259,294-296` | `[V]` La alteración no se mantiene en el compás | Altura incorrecta | Estado de alteraciones por compás |
| TH-28 | S2 | `abc_score_parser.dart` | `[V]` Sin `(3`; armadura nunca asignada | Compás desbordado | Grupos irregulares + armadura |
| TH-29 | S1 | `score_playback_coordinator.dart:89-104`; `note_entity.dart:58-65` | `[V]` Cb4 → 71 (correcto: 59); B#3 → 48 (correcto: 60) | Reproducción una 7ª M o una octava fuera | Codec canónico |
| TH-30 | S2 | `score_playback_coordinator.dart:218-275` | Ligaduras re-articuladas; `noteOff(midi)` apaga la misma altura en otra voz | Unísonos cortados | Registro por (voz, pitch) |
| TH-31 | S1 | `real_sheet_music_painter.dart:570-608` | La alteración se dibuja según el nombre e ignora la armadura | En F mayor, Si4 se lee como Sib | Algoritmo de alteraciones |
| TH-32 | S1 | `real_sheet_music_painter.dart:617,639,645` | La corchea con puntillo sale sin banderilla | Se ve como una negra con puntillo | Figura base = duración / 1,5 |
| TH-33 | S2 | `real_sheet_music_painter.dart:561,617` | Puntillo solo en 12, 6 y 3 | Redonda con puntillo sin puntillo | Tabla de figuras |
| TH-34 | S2 | `real_sheet_music_painter.dart:477,729-736` | Barras agrupadas por negra incluso en 6/8 | Agrupación 2+2+2 | Agrupación métrica |
| TH-35 | S2 | `real_sheet_music_painter.dart:630-636`; `smufl_glyph_path_engine.dart:123-135` | Plicas de longitud fija | Las plicas no tocan la barra | Extender hasta la barra |
| TH-36 | S2 | `real_sheet_music_painter.dart:658-679` | La ligadura apunta a `notes[idx+1]` | Ligaduras hacia la nota equivocada | Siguiente nota de igual altura y voz |
| TH-37 | S2 | `smufl_glyph_path_engine.dart:13-31` | Codepoints SMuFL correctos pero sin uso; Bravura no está en el proyecto | Incumple AGENTS.md §4.2 | Empaquetar Bravura (OFL) y metadatos de anclaje |
| TH-38 | S2 | `real_sheet_music_painter.dart` | Las plicas ignoran voz y pentagrama | Polifonía ilegible | Plica por voz y por acorde |
| TH-39 | S1 | `exercise_generator/domain/algorithmic_exercise_generator.dart:61-65,216-227` | `[V]` Re menor armónica → Reb5; Fa# mayor → Fa5 | Escalas pedagógicas mal deletreadas | Deletreo diatónico |
| TH-40 | S3 | `algorithmic_exercise_generator.dart:83-86` | Armadura 0 y 4/4 fijos | Sin armadura | Calcularla |
| TH-41 | S1 | `chord_analyzer/domain/chord_entity.dart:111-117`; `polyphonic_chord_recognizer.dart:56` | `[V]` Eb → "D#"; Bb7 → "A#7" | Cifrado inválido | Deletreo por intervalos |
| TH-42 | S1 | `polyphonic_chord_recognizer.dart:41-69,145` | `[V]` C5 → Gsus4; CmMaj7 → D#aug; C6 → Am7; Bm7b5 → Bdim; C9 → C7 | Identificación errónea; sin inversiones | Vocabulario ampliado; detección del bajo |
| TH-43 | S3 | `harmonic_tutor/domain/harmonic_role_entity.dart:107-115,162-186` | 7ª menor siempre 7/4 | Consejo de afinación discutible | 9/5 o 16/9 según contexto |
| TH-44 | S1 | `instrument/domain/instrument_transposition_service.dart:59-94` | `[V]` Lab4 → "La#4" para clarinete en Sib | Partes transpuestas ilegibles | Transposición por intervalo |
| TH-45 | S1 | `instrument_transposition_service.dart` | La armadura no se transpone | Partes sin armadura correcta | `Key.transpose` |
| TH-46 | S2 | `instrument/domain/instrument_profile_entity.dart:302` | `[V]` Viola en clave de Sol | Clave incorrecta | `alto`; añadir tenor y Sol-8 |
| TH-47 | S3 | `instrument_profile_entity.dart:15-23,196,207` | Dos fuentes de verdad para la transposición | Incoherencia | Derivar una de la otra |
| TH-48 | S1 | `score_editor/domain/score_editor_domain.dart:254-277,325-334` | `[V]` Transponer F mayor +1 da armadura −1 y notas en sostenidos, vía float | Armadura incoherente | Transposición por intervalo |
| TH-49 | S2 | `mcp/modules/notation_editor_mcp_module.dart:826-857` | `insert_note` acepta "H4" | Entrada inválida aceptada | Validar con el codec |
| TH-50 | S3 | `score_editor_domain.dart:29-33,313-319` | Recorte en la barra sin ligadura | Duración perdida | Dividir con ligadura |
| TH-51 | S2 | `song_decomposer_service.dart:707-731`; `instrument_pedagogy_adapter_engine.dart:120-135` | Desplazamiento de octava nota a nota | Contorno melódico roto | Desplazar la frase completa |
| TH-52 | S3 | `song_decomposer_service.dart:480-538` | Armonía = tríada sobre la primera nota del compás | Armonización ingenua | Grados diatónicos |
| TH-53 | S2 | `core/dsl/domain/tunner_dsl_interpreter.dart:441-449` | `[V]` `-1/4` → −500 ms; `1/0` → 1/4; sin diagnóstico | Viaje temporal | Validación semántica |
| TH-54 | S2 | `tunner_dsl_interpreter.dart:373-431` | `[V]` "H4" → 60; C9 → 120 (el codec da 108) | Alturas erróneas silenciosas | Reutilizar el codec |
| TH-55 | S1 | DSL AST/lexer `:13-25` | Sin key, meter, track, instrumento, velocity, ligadura, tuplet ni compilación a Score | El DSL no sirve como formato de composición MCP | Gramática ampliada + compilador AST→Score |
| TH-56 | S2 | `core/dsl/infrastructure/studio_os_audio_kernel_bridge.dart:194-231,285-310` | Agenda con `Timer` de Dart; `pause` no pausa; tope de 10 s | Jitter; transporte incoherente | Secuenciador por muestras en el motor |
| TH-57 | S3 | `canonical_pitch_notation_codec.dart:186,231` | `[V]` Octavas 0..8; "Mi bemol 4" → E4 | Extremos irrepresentables | Octavas −1..9; error explícito |
| TH-58 | S2 | 11 conversores duplicados (codec, DSL, playback, `note_entity`, transposición, parsers MusicXML/MIDI, painter, PDF, lecciones, terminal) | `[V]` C##4: 62/62/−1/−1/null; C9: 108/120 | Resultados distintos según la ruta | Un único conversor canónico |
| TH-59 | S2 | `integration_test/musicxml_midi_roundtrip_integration_test.dart` | Solo Do-Re-Mi-Fa en negras; nunca reparsea el MIDI | No detecta TH-04/15/16/19-26 | Corpus de ida y vuelta (plan, Fase 0) |
| TH-60 | S2 | `universal_importer/domain/vector_omr_engine.dart:81,553-566` | OMR siempre en clave de Sol y 4/4, sin alteraciones | Mano izquierda del piano desplazada | Detectar clave, armadura y compás |
| TH-61 | S3 | `score_tree.dart:43,257,292` | `baseBpm` 75 vs 120; `hashCode` XOR | Default inconsistente | Unificar; `Object.hash` |

**Carencias del modelo para representar una canción completa:** altura deletreada; tonalidad con modo y cambios de tonalidad; microtonos por nota; duraciones racionales y tuplas anidadas; notas de adorno; anacrusa; compases aditivos (3+2+2/8); mapa de tempo con accel/rit y swing; secciones y forma (repeticiones, voltas, D.C., D.S., Coda); partes con instrumento, programa GM, canal, clave por pentagrama, transposición, rango y tablatura; mapa de percusión; dinámicas, articulaciones, *slur* distinto de *tie*, ornamentos y pedal; cifrado americano y números romanos; letras con sílabas y melismas; metadatos; polifonía real respetada por todos los consumidores.

---

## 6. Frente E — Servidor MCP (ejecutado por stdio)

**Contexto verificado.** El servidor arranca con 17 módulos: 162 tools, 71 resources y 41 prompts. No importa Flutter. Con `dart build cli` y AOT, stdout queda limpio. El flujo crear partitura → insertar notas y acordes → exportar MusicXML/MIDI/ABC/PDF/WAV → reimportar **funciona y es real** (no es un mock). El MIDI sale en SMF format 1 con PPQ 480. `tunner_os_execute` es un intérprete interno y no una shell. El servidor sobrevivió a todas las entradas malformadas.

| ID | Sev | Ubicación | Evidencia | Impacto | Corrección |
|---|---|---|---|---|---|
| MCP-01 | S0 | `bin/tunner_mcp_server.dart:24` | `[V]` Lanzado sin `--workspace` desde `/`, `tunner_server_health` devuelve `workspacePath:"/"` | El LLM obtiene lectura y escritura sobre todo el sistema de archivos del usuario (la escritura se infirió del código; no se ejecutó fuera del sandbox) | `--workspace` obligatorio o un default en el directorio de soporte de la app; rechazar `/` y `$HOME` |
| MCP-02 | S1 | Resolvers léxicos en `notation_editor:1823`, `synth_drone:976`, `autotune_metronome:712`, `instruments:1435`, `harmony_chords:947`, `tuner_acoustic:776`, `importers_omr:915`, `pedagogy_eval:954` | `[V]` Con un symlink `ws/escape -> ../outside` se escribieron MIDI, ABC, MusicXML, PDF y WAV fuera del workspace, y se leyeron archivos privados | Escape del sandbox | Un único `WorkspacePathGuard` con `resolveSymbolicLinksSync()` que rechace symlinks en el último componente (hoy hay 13 resolvers distintos) |
| MCP-03 | S1 | `mcp/protocol/mcp_stdio_transport.dart:78`; `mcp_dispatcher.dart:91` | `[V]` Con un render largo en curso, un `ping` tardó 8,21 s; `notifications/cancelled` se ignoró y se escribió un WAV de 57,6 MB | Bloqueo de cabeza de línea; nada se puede abortar | Despacho concurrente con `CancelToken`; DSP pesado en `Isolate.run`; `notifications/progress` |
| MCP-04 | S1 | `notation_editor_mcp_module.dart:957` | `[V]` `compose_measures{index:1000000}` → `resources/read` tardó 110 s, devolvió 195 MB y llevó el RSS a 830 MB | DoS con una sola llamada | Tope de compases; paginación; tope de bytes por respuesta |
| MCP-05 | S1 | `CanonicalPitchNotationCodec.parseOrDefault`; `_handleInsertNote` (`:815`) | `[V]` "XYZ" se exporta como C4 y sobrescribe el C4 real; C9 sale como C8; Fx4 como F4; 1,333 ticks se truncan a 1; el desborde del compás se recorta sin aviso; `bpm:999` se recorta a 300 | Corrupción musical silenciosa: rompe el determinismo, que es el requisito central | Validación estricta con `isError` y sin fallbacks |
| MCP-06 | S1 | `bin/tunner_mcp_server.dart` con `dart run` | `[V]` stdout empieza con `Running build hooks...` antes del primer frame | Con `dart run` el servidor es inutilizable | Script `tool/build_mcp.sh`; a futuro, extraer un paquete Dart puro `tunner_core` |
| MCP-07 | S1 | `project_library_mcp_module.dart:812-863` | `[V]` `song_decompose` produce 4 stems que no son exportables; el score activo queda solo con la melodía | La armonización disponible no se puede renderizar | Fusionar los stems como partes; tool `tunner_harmonize` |
| MCP-08 | S2 | `mcp_dispatcher.dart:15` | Siempre responde `2024-11-05` | Sin `structuredContent`, `outputSchema`, `annotations` ni `resource_link` | Negociar la versión estable vigente del protocolo |
| MCP-09 | S2 | `mcp_primitives.dart:157` | Usa la clave `structuredData`, que no existe en el spec | Los clientes la ignoran; payload duplicado | `structuredContent` + `outputSchema` |
| MCP-10 | S2 | `mcp_dispatcher.dart:64-80` | `[V]` `title:123` → `-32603` con un TypeError de Dart | Sin validación de schema; filtra detalles internos | Validador de `inputSchema` en el registry |
| MCP-11 | S2 | Módulos (`McpException`) | Mezcla de `isError` y errores JSON-RPC para fallos de ejecución | El LLM no puede autocorregirse | Convertir a `McpToolResult.error` |
| MCP-12 | S2 | `notation_editor_mcp_module.dart:769,846`; importers/library | `[V]` `transcribe_wav` y luego `undo` dejan el score vacío; id y compositor se arrastran entre partituras | Pérdida de datos; sesiones incoherentes entre módulos | `ScoreSession` central en `TunnerHeadlessFacade` |
| MCP-13 | S2 | `canonical_musicxml_exporter.dart:255,282` | Silencio de 14 ticks exportado como `half` sin puntillo; orden XSD inválido; sin `tie stop` (= TH-05/09/10) | MusicXML inválido según el esquema | Ver TH-05, TH-09, TH-10 + validación XSD en un test |
| MCP-14 | S2 | `synth_drone_mcp_module.dart:885` | `[V]` Un piano de 2 pentagramas genera stems voice, piano, guitar y metronome | Stems de plantilla con una guitarra inventada | Un stem por parte real |
| MCP-15 | S2 | `core_audio` select_device; `studio_audio_device_matrix_service.dart:196-219`; master_capture; `pedagogy_eval_mcp_module.dart:925`; dj_analyze | `[V]` Dispositivo inexistente aceptado; `master_capture` reporta un archivo que no existe; PDF con `PedagogicalSessionData.sample()` (88,5 %); silencio analizado como 120 bpm en Abm | Datos fabricados presentados como reales | `isError` "no disponible en headless" o `simulated:true` |
| MCP-16 | S2 | `tools/list` | `[V]` 88.699 bytes (~22k tokens); 580 de 677 parámetros sin descripción; la unidad de los ticks no se documenta; snake_case y camelCase mezclados; sin `annotations` | El LLM adivina que 4 ticks son una negra | Perfil `--toolset=composition` (~13 tools) con todos los parámetros descritos |
| MCP-17 | S2 | `score_tree.dart:29` | Resolución de semicorchea; sin velocity, dinámicas, partes ni tempo map (= TH-02) | Bloquea "componer con fundamento" | Ver plan, Fase 2 |
| MCP-18 | S2 | `importers_omr_mcp_module` transcribe_wav | `[V]` Un WAV truncado o con ceros devuelve `hasResult:true` con 0 notas | Falso éxito | Validar RIFF/fmt/data |
| MCP-19 | S2 | `transcribe_wav` vs `vocal_wav_to_score` | `[V]` Dos transcriptores con resultados distintos; uno pierde Mi4 y ninguno re-articula notas repetidas | Tarareo → notas frágil | Pipeline único: onsets + pYIN/MPM + estimación de tempo y tonalidad con confianza |
| MCP-20 | S3 | `mcp_stdio_transport.dart:112,126` | `[V]` Un mensaje sin `jsonrpc` responde con `id:null` | El cliente queda esperando | Devolver el id parseado |
| MCP-21 | S3 | `mcp_dispatcher.dart:89,128` | `tools/*` funciona antes de `initialize` | No se aplica el ciclo de vida | Rechazar hasta que llegue `initialize` |
| MCP-22 | S3 | `mcp_registry.dart:118` | Tool desconocida → `-32601` | El spec usa `-32602` | Cambiar el código de error |
| MCP-23 | S3 | `mcp_json_rpc_message.dart` | Responde a respuestas; `id:null` se trata como notificación | Viola JSON-RPC | Ignorar respuestas; rechazar `id:null` |
| MCP-24 | S3 | Protocolo | Faltan `logging/setLevel`, `completion` y `resources/templates`; batch rechazado aunque es obligatorio en la versión anunciada | Conformidad incompleta | Implementar o anunciar la versión correcta |
| MCP-25 | S3 | `notation_editor_mcp_module.dart:746` | El pentagrama 2 se crea en voz 2 y queda un silencio huérfano | Voces fantasma | Numerar las voces por pentagrama |
| MCP-26 | S3 | `mcp/ipc/tunner_ipc_bridge.dart` | No se usa; TCP en loopback sin autenticación | La sincronización con la GUI es código muerto | Integrarlo con token o retirarlo |
| MCP-27 | S3 | tuner_acoustic / dsl | `[V]` `1e308` Hz → "C#1019"; temperamento inexistente aceptado; `1/0` → 500 ms | Fallbacks silenciosos | Validar enums y el rango de 27,5-4186 Hz |
| MCP-28 | S3 | `test/mcp/e2e/tunner_mcp_server_e2e_test.dart` | El "e2e" corre in-process | No detecta MCP-06 | `Process.start` sobre el binario AOT |
| MCP-29 | S3 | `build/tunner_mcp_server` | El binario es anterior a 27 archivos fuente | Los clientes ejecutan código viejo | Build en CI; hash de build en `serverInfo` |
| MCP-30 | S3 `[NV]` | `bin/tunner_mcp_server.dart:57` | Sin `runZonedGuarded`; timers del DSL fuera de `dispatch` | Un error asíncrono mataría el proceso | `runZonedGuarded` con log a stderr |
| MCP-31 | S3 | Payloads de export | Binarios en base64 dentro de `text` | Desperdicio de tokens | `resource_link` con mimeType |

---

## 7. Frente F — Arquitectura, Seguridad, Tests, CI y Documentación

| ID | Sev | Ubicación | Evidencia | Impacto | Corrección |
|---|---|---|---|---|---|
| SEC-01 | S1 | `project_format/data/tunner_binary_project_codec.dart:54` vs `core/packaging/infrastructure/tunner_package_codec_service.dart:119`; `main_app_shell.dart:599`; `modular_rack_viewmodel.dart:1156-1183` | Dos formatos incompatibles con la misma extensión `.tunner` (TUNP binario y ZIP) | Un proyecto del rack no se abre desde el explorador; excepción sin manejar | Dispatcher por magic bytes, formato único y manejo del error |
| SEC-02 | S1 | `universal_importer/data/pdf_score_parser.dart:352-355` | Inflado completo antes de comprobar 32 MB; sin presupuesto acumulado | Bomba de descompresión en PDF → OOM | Inflado acotado por chunks en un Isolate |
| SEC-03 | S1 | `core/audio/infrastructure/ffi/native_dsp_ffi_bridge_native.dart:96-106` | Carga `libtunner_dsp.so` desde el directorio de trabajo y por nombre a secas | Plantado de una librería nativa maliciosa | Cargar solo desde el bundle |
| SEC-04 | S1 | `local_project_storage_repository.dart:52,80`; `local_disk_studio_file_system_repository.dart:290` | Escritura no atómica sobre el destino | Proyecto corrupto ante un crash o corte de luz | `atomicWrite` (tmp + fsync + rename + `.bak`) |
| ARCH-01 | S1 | `studio_audio_input_engine.dart:20,76-82,139,231`; `studio_audio_channel.dart:22-26`; `pitch_detector_service.dart:36-43`; `audio_synthesizer_service.dart:36,46`; `audio_playback_service.dart:26,34`; `local_disk_studio_file_system_repository.dart:64,371` | El código de producción ramifica con `Platform.environment['FLUTTER_TEST']` | **Los 1665 tests validan ramas falsas**; la ruta real no tiene tests | Eliminar esas ramas; inyectar fakes por puertos |
| ARCH-02 | S2 | `lib/**` (grafo de imports) | Una SCC de 30 unidades, incluida `app`; otra de 8 features a nivel dominio (`tuner_project_package_transfer` ↔ `song_decomposer` ↔ `stem_audio_synthesizer`, etc.) | Ningún feature es aislable | Shared kernel `core/music_domain`; inversión de dependencias |
| ARCH-03 | S2 | `dj_console_modal.dart`, `modular_studio_rack_view.dart`, `main_app_shell.dart` | `Provider<StudioCompositionRoot>` usado como service locator | Ciclo app ↔ features | Inyectar ViewModels y puertos tipados |
| ARCH-04 | S2 | 23 imports presentation→infrastructure (`main_app_shell.dart:8,49-54,224-233`, `dj_track_loader_modal.dart:3,197`, `core/audio/presentation/panels/*`) | El shell instancia motores concretos como fallback | Composition root en la sombra; viola AGENTS §3.2 | Tipar contra interfaces |
| ARCH-05 | S2 | `studio_composition_root.dart:104-106` vs `main_app_shell.dart:166`, `composition_notation_workspace_view.dart:114`, `dj_deck_patchbay_bridge.dart:40` | El root crea un patchbay `isolated()` que nadie usa; la UI usa el singleton | Estado duplicado entre GUI, root y MCP | Inyectar `root.patchbayService` |
| ARCH-06 | S2 | `studio_audio_engine.dart:8-9`, `studio_patchbay_routing_service.dart:28-29`, `studio_workspace_file_system_service.dart:18`, `studio_theme_catalog_service.dart:10`, `studio_icon.dart:31,75`, `rack_unit_card.dart:501-502` | Singletons `factory`; `TunerViewModel()` estático en el rack que nunca se libera | Fugas; estado compartido entre tests | Instancias solo en el composition root |
| ARCH-07 | S2 | `test/core/architecture/arch_1_clean_architecture_boundaries_test.dart`; `domain_purity_audit_test.dart:8-14` | Regex que solo ve comilla simple; solo 3 directorios; sin regla presentation→infra ni detección de ciclos | ARCH-02 y ARCH-04 pasan en verde | Test basado en grafo con allowlist |
| ARCH-08 | S2 | `smufl_glyph_path_engine.dart:13-31`; `pubspec.yaml` | Sin fuente SMuFL; el README afirma "Bravura" (= TH-37) | Afirmación falsa; incumple AGENTS §4.2 | Empaquetar Bravura (OFL) |
| ARCH-09 | S3 | `media_vault/domain/in_memory_media_vault_repository.dart`; `dart:isolate` en 4 archivos de dominio | Infraestructura en el dominio | Pureza de capas parcial | Mover a `data/` |
| ARCH-10 | S3 | `tuner_viewmodel` (3212), `main_app_shell` (2054), `composition_notation_workspace_view` (1948), `dj_console_view_model` (1501) | Clases gigantes con demasiadas responsabilidades | Mantenimiento y cobertura difíciles | Partir por casos de uso |
| SEC-05 | S2 | `tunner_package_codec_service.dart:137-143,218-236,276,316`; `tunner_project_manifest_entity.dart:122-124` | Manifiesto inflado antes del chequeo; se confía en el tamaño declarado; casts sin mapear a excepciones propias; sin `schemaVersion` | DoS y crash con un ZIP malformado | Presupuesto por bytes reales; excepciones tipadas; migraciones |
| SEC-06 | S2 | `tuner_viewmodel.dart:820-828` | Unzip + SHA-256 de hasta 250 MB síncronos en UI | ANR | `Isolate.run` |
| SEC-07 | S2 | `studio_composition_root.dart:205`; `headless_composition_root.dart:211`; `local_project_storage_repository.dart:128-131`; `modular_rack_viewmodel.dart:~1188` | Confinamiento de rutas desactivado en GUI y headless; preset escrito en una ruta relativa al CWD | Escrituras fuera del workspace; fallo en móvil | Inyectar la raíz; sanear los nombres |
| SEC-08 | S2 | `atomic_json_file_persistence_service.dart:85-95,148-154`; `app_user_settings_entity.dart:313-338` | Un campo corrupto devuelve los defaults y el siguiente guardado los persiste; casts escalares duros | Pérdida total del historial y del perfil | Cuarentena `.corrupt-<ts>`; parseo tolerante; versión de esquema |
| SEC-09 | S2 `[NV Android]` | `local_disk_studio_file_system_repository.dart:69-83`; `json_local_persistence_service.dart:24-30` | `$HOME/Documents` fijo; sin HOME cae a temp | Proyectos en un directorio que el SO puede purgar | `getApplicationSupportDirectory()` |
| SEC-10 | S2 | `local_disk_studio_file_system_repository.dart:315-350` | `rename` pisa el destino; borrado recursivo definitivo | Pérdida de datos | Comprobar el destino; papelera `.trash` |
| SEC-11 | S2 | 31 lecturas `readAsBytes`/`readAsString` sin límite | Sin `stat()` previo | OOM | Tope por tipo de archivo |
| SEC-12 | S2 | `ffmpeg_audio_transcoder_service.dart:44-64,98-140` | Sin timeout; candidato `C:\ffmpeg\bin\ffmpeg.exe`; `runInShell` | Cuelgues; hijack del binario en Windows; MP3 no funciona offline en móvil | Decoder empaquetado (FFI) o timeout + rutas confiables |
| SEC-13 | S3 | `tunner_ipc_bridge.dart:131-176`; `mcp_stdio_transport.dart` | Sin longitud máxima de frame | OOM local | Tope por frame |
| SEC-14 | S3 | `audio_dsp_command_handler.dart:130-142`; `tunner_os_kernel.dart:229-249` | `dsp bench` sin límites, síncrono y sin liberar la cadena nativa | Congelamiento; fuga nativa | Clamp; isolate; `dispose` |
| SEC-15 | S3 | `tunner_package_codec_service.dart:15` | SHA-256 llamado "firma criptográfica" | Da integridad, no autenticidad | Corregir la redacción o firmar con Ed25519 |
| TEST-01 | S1 | `coverage/lcov.info` (2026-11-13) | 179 entradas para 505 archivos; sin `core/`, `mcp/` ni `app/` | El 80,2 % es engañoso; el DoD no es verificable | Regenerar en CI con umbral |
| TEST-02 | S2 | `test/` | `project_format` 1 test, `core/channels` 1, `core/logging` 0; `local_project_storage_repository` 1,9 %, `ffmpeg` 2,2 %, `posix_file_gateway` 0 %, `sf2_parser` 8,9 %, `pitch_detector_service` 11,5 % | La E/S crítica no tiene tests | Tests con `Directory.systemTemp` y fakes |
| TEST-03 | S3 | `widget_test.dart` y 5 suites de UI | Solo `isNotNull`/`findsOneWidget` | Sin valor de regresión | Afirmar estado y valores |
| TEST-04 | S3 | `test/features/tuner/mcleod_pitch_method_test.dart:49,60` | "sub-cent" con `closeTo(440, 0.5)` (≈ ±1,97 c) | Afirmación no verificada | Tolerancia en cents |
| TEST-05 | S3 | `integration_test/*` | La CI no los ejecuta; 2 de 3 no usan la binding | Sin e2e real | Job xvfb |
| CI-01 | S2 | `.github/workflows/ci.yml` | Un solo job en Ubuntu | Sin matriz de SO, builds de plataforma, umbral de cobertura, `dart format`, integration tests ni build del binario MCP | Ver plan, Fase 0 |
| DEP-01 | S3 | `pubspec.yaml` | archive 4.7.1, file_picker 13.4.1, audioplayers 6.8.1, record 7.2.0 (mayor), xml 7.1.0 (mayor) disponibles | Deuda menor | Subir las menores; evaluar las mayores en una rama |
| DEP-02 | S3 | `analysis_options.yaml` | Sin `strict-casts`/`strict-inference`; 425 casts duros; 33 `catch (_)` | Raíz de SEC-05 y SEC-08 | Modo strict + `avoid_dynamic_calls` + `discarded_futures` |
| HYG-01 | S3 | raíz | El `.so` local (ignorado por git) es anterior a la fuente; los tests lo cargan | Tests contra binario viejo | Generar el `.so` en `build/` |
| HYG-02 | S3 | `TUNER/lib/{data,domain,presentation}` | Directorios vacíos del esqueleto inicial; dos `AGENTS.md` divergentes (rutas de plantillas) | Confusión para agentes | Eliminar; un único `AGENTS.md` canónico |
| DOC-01 | S2 | `RELEASE_NOTES_v1.0.md:5` | "480+ pruebas" contra "1,185" en el mismo archivo (la realidad: 1665) | Contradicción interna | Métricas generadas automáticamente |
| DOC-02 | S2 | README:26,375 | "sub-10 ms", cuando la realidad es ≥ 75 ms (DSP-03) | Afirmación falsa | Documentar la latencia real |
| DOC-03 | S2 | README:16,53 | "±0,1 cents" sin validación | Sin verificar | Benchmark en un spike |
| DOC-04 | S2 | README:10,13 | "C SIMD y Rust": es C escalar, no hay Rust, y iOS/macOS no integran el nativo | Afirmación engañosa | Integrar en Xcode y corregir los textos |
| DOC-05 | S3 | README:16 | `.tun` vs `.tunner` | Confusión | Corregir |
| DOC-06 | S3 `[NV]` | RELEASE_NOTES §5; `dart:io` en 41 archivos | Web anunciado sin imports condicionales | Probable `UnsupportedError` | Quitar Web o condicionar los imports |
| DOC-07 | S3 | `docs/spikes/` | 1 solo spike pese a TD-PSOLA, OMR, Schroeder y HRTF | Incumple AGENTS §5.2 | Spikes con benchmarks |

**Cobertura (lcov obsoleto, orientativo):** practice_evaluator 34,1 %, modular_rack 62,5 %, customization 67,1 %, audio_synthesizer 67,5 %, instrument 68,8 %, dj_console 70,4 % (con 47 archivos ausentes), persistence 71,4 %. Sin datos: todo `core/*`, `mcp`, `app`, harmonic_tutor, media_vault, pedagogy y project_format.

**Verificado correcto:** ningún `domain/` importa Flutter, `dart:io` ni plugins; no hay imports data→presentation ni core→features; la protección anti zip-slip y el límite del códec TUNP funcionan; no hay inyección de comandos (`Process.*` solo con listas de argumentos).

---

## 8. Estado de DOC-AUDIT-2026-001 (2026-11-23)

| Estado | Hallazgos |
|---|---|
| **Corregidos (≈ 30)** | `writeFromSync` en audio; fugas de `studio_audio_channel`; `bufferSize`; master console atomizada (255 LOC); DC offset real; guardas del strobe; Nyquist del drone; colisión de ID en el DJ; `fromMap` del mixer; ruta del vault; NaN en el waveform del vault; reset del bus del rack; `Icons.clear`; `_safeNotify` del patchbay; `RegExp` estáticos y `shouldRepaint` del painter; `clamp` del editor; `processPracticeTake` async; zip-bomb TUNP; rango del ear trainer; `_tokenize` con acentos; maestrías falsas; 261,63 Hz falsos; evaluador vocal ante silencio; snackbar falso de PDF; fuga de `masterClock`; `onCommandSubmitted`; `setTokens`; manifiesto de `StudioIcon`; docking flotante; `ValueKey` de tabs; comandos falsos del kernel (1306 → 251 LOC); scheduler del DSL; Flutter en `app_user_settings_entity` |
| **Parciales** | Metrónomo compuesto (DSP-12); parseo SF2 síncrono (SYN-36); `repeat()` del beat gauge; telemetría del shell (UI-09) |
| **Persisten** | God classes (y empeoraron: 19 → 50); drone acoplado al VM; A4=440 en el synth; DFT en `build()` (UI-03, DSP-22); god files del DJ; import del composition root; singleton del patchbay (ARCH-05); `paint()` de 690 LOC; `TunnerThemePalette`; export síncrono (UI-11); `parseMelodyText` en build; importer sin Isolate (SEC-02); `transcribeAudioFile` síncrono; `compareTakes` por tick (UI-07); PDF y `crypto` en el dominio; datos vocales falsos (UI-05); infraestructura concreta en el shell (ARCH-04); stub de actualizaciones (UI-09); `customization` legacy (UI-23) |

---

## 9. Decisiones Arquitectónicas Requeridas del Creador

| ID | Decisión | Opciones | Recomendación técnica |
|---|---|---|---|
| D-1 | Motor de audio en tiempo real | (a) Seguir con `audioplayers`; (b) motor C propio sobre **miniaudio** vía `dart:ffi` (pull-based, mezcla por muestra, buses, limitador); (c) paquete `flutter_soloud` (SoLoud sobre miniaudio) | **(b)**: un solo binario offline en las 5 plataformas, coherente con AGENTS.md §3.1; reemplaza SYN-17/18/19/20 y DSP-13. (c) es el atajo si se acepta la dependencia |
| D-2 | Sintetizador SF2 | (a) Corregir el motor Dart actual; (b) integrar **TinySoundFont** (C, licencia MIT) en el mismo binario FFI | **(b)** para la reproducción; conservar el parser Dart solo para validación |
| D-3 | Banco GM incluido | GeneralUser GS, FluidR3_GM, MuseScore_General (verificar licencias y tamaño) | Un banco GM libre con licencia compatible, más el banco procedural renombrado como "Procedural" |
| D-4 | Representación temporal | (a) PPQ entero alto (960); (b) duraciones racionales | **(a) PPQ 960** + `TupletRatio`: compatible con MIDI y MusicXML (`divisions`) y con la aritmética entera |
| D-5 | Paquete del servidor MCP | (a) Seguir dentro de la app Flutter; (b) extraer `packages/tunner_core` (Dart puro) + `packages/tunner_mcp` | **(b)** elimina MCP-06 y fuerza la pureza del dominio |
| D-6 | Plataforma Web | (a) Mantenerla anunciada; (b) retirarla hasta que tenga imports condicionales | **(b)** mientras no haya motor de audio web |
