# Plan de Implementación Maestro — Auditoría v2: Estabilidad, Verdad Acústica y MCP-Compositor

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-AUDIT2-2026-001`
- **Título de la Implementación:** `Remediación integral de DOC-AUDIT-2026-002: estabilidad → verdad → núcleo musical → motor de audio → MCP-compositor`
- **Fase del Proyecto:** `Global (Fases P0–P8 de este plan)`
- **Estado:** `Propuesto`
- **ADR Relacionado:** A redactar en cada fase (ver §6). Base: [ADR-0001](../04_adrs/0001_in_process_isolate_clock_and_dsp_pipeline.md), [ADR-0103](../04_adrs/0103_native_dsp_ffi_bridge_and_bare_metal_acceleration.md)
- **Documento Funcional Base:** [DOC-AUDIT-2026-002](../05_audits/2026-11-29_auditoria_forense_integral_v2.md)
- **Punto de restauración:** `c6a89e4` (main, 2026-11-29). En esa versión los 1665 tests están en verde y `flutter analyze` está limpio.

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Convertir Tunner en una base **estable, veraz y musicalmente correcta** sobre la cual un agente LLM, vía MCP, pueda componer con fundamento: pedir o tararear una canción y especificar tonalidad, acordes, instrumentos y notas. Tunner produce entonces una partitura correcta y la **ejecuta** en un estudio con instrumentos reales, en las cinco plataformas (Linux, Windows, macOS, Android e iOS).

Valor medible al cierre del plan:

| Métrica | Hoy (verificado) | Objetivo |
|---|---|---|
| Rebuilds del shell por segundo en reposo con el micrófono activo | ~43 (×6 pestañas) | ≤ 1 (solo widgets de telemetría a vsync) |
| Latencia de pitch, captura → UI | ≥ 75 ms | ≤ 30 ms (ventana adaptativa), ≤ 12 ms en registro agudo |
| Error de octava A7–C8 | 100 % de los casos con armónicos | 0 % |
| Acorde en vivo correcto (corpus de 24 acordes) | ~10 % | ≥ 95 % |
| Ortografía correcta en ida y vuelta MusicXML/MIDI/ABC (corpus de 30 piezas) | Falla con bemoles, ligaduras y tresillos | 100 % |
| Instrumentos reales (muestras) por MCP | 0 | Banco GM de 128 programas + percusión |
| Click del metrónomo (jitter p99) | Decenas de ms (archivo temporal por click) | ≤ 1 ms (mezcla por muestra) |
| Hallazgos S0/S1 abiertos | 80 (11 S0 + 69 S1) | 0 |

### 1.2 Límites del Alcance

- **Incluido:** todos los hallazgos S0, S1 y S2 de DOC-AUDIT-2026-002; los S3 que estén en el camino de un cambio mayor.
- **Excluido en esta iteración:**
  - separación de stems por IA (SYN-32 solo se renombra);
  - HRTF con HRIR reales (SYN-44 solo se renombra);
  - OMR avanzado (TH-60, salvo clave/armadura/compás);
  - plataforma Web (decisión D-6);
  - rediseño estético OLED (lo cubre el Plan Audit 01 existente).

### 1.3 Orden de las fases (decisión del creador: *estabilidad primero*)

```
P0 Red de seguridad ──► P1 Estabilidad y rendimiento ──► P2 Verdad (cero placebo)
                                                              │
        ┌─────────────────────────────────────────────────────┘
        ▼
P3 Núcleo de teoría musical ──► P5 Formatos y notación ──┐
P4 Motor de audio nativo  ─────────────────────────────── ┼──► P6 MCP-Compositor ──► P7 Tarareo→Partitura
                                                          │
P8 Arquitectura y deuda (continuo, en paralelo desde P1) ─┘
```

P3 y P4 son independientes entre sí y pueden ejecutarse en paralelo. P6 requiere P3, P4 y P5.

---

## 2. Análisis de Dependencias y Tecnologías

- **Dart SDK** `^3.11.5`; **Flutter** `3.41.x` estable (canal vigente en CI y en local).
- **Nuevas dependencias propuestas** (cada una requiere ADR y verificación de licencia):

| Componente | Uso | Licencia | Fase | Decisión |
|---|---|---|---|---|
| miniaudio (C, single-header) | Motor de E/S full-duplex pull-based en las 5 plataformas | MIT-0 / dominio público | P4 | D-1 |
| TinySoundFont (C, single-header) | Reproducción SF2 conforme a la especificación | MIT | P4 | D-2 |
| pffft o kissfft (C) | NSDF por FFT, croma, convolución particionada | BSD | P1/P4 | — |
| Banco GM libre (GeneralUser GS / FluidR3_GM / MuseScore_General) | Instrumentos reales | Verificar | P4 | D-3 |
| Bravura (OTF + metadata JSON) | Tipografía SMuFL | SIL OFL 1.1 | P5 | — |
| Native Assets (`hook/build.dart`, estable en Dart 3.11) | Compilar `native/` para las 5 plataformas | — | P0/P4 | sustituye a `scripts/build_native_dsp.sh` |

- **Riesgo tecnológico:**
  - Sí, introduce FFI ampliado: un hilo de audio nativo con callback C. El callback **no** cruza a Dart: Dart solo envía comandos por una cola lock-free SPSC y lee medidores de una memoria compartida.
  - Afecta al bucle principal de Flutter **positivamente**: retira trabajo del isolate de UI.

---

## 3. Plan Paso a Paso de Ejecución

> Convención: cada paso referencia los IDs de DOC-AUDIT-2026-002. Cada fase termina con su propio *gate* (§5). Cada PR toca una sola fase.

### Fase P0 — Red de Seguridad (prerrequisito de todo lo demás)

Objetivo: que los tests detecten la verdad acústica y musical, y cerrar los riesgos de seguridad que pueden dañar datos del usuario.

**P0.1 Eliminar las ramas de test en producción (ARCH-01).**
- [ ] Quitar todo `Platform.environment['FLUTTER_TEST']` de `lib/`.
- [ ] Inyectar los fakes por puertos desde los tests.
- [ ] Gate: `grep -r FLUTTER_TEST lib/` sin resultados.

**P0.2 Corpus de verdad acústica (`test/golden_acoustic/`).**
- [ ] Generador determinista de senoides y espectros armónicos (1/h, 1/√h, fundamental débil, ruido de −30 dB) en 27,5…4186 Hz, a 44,1, 48 y 96 kHz.
- [ ] Aserciones en **cents**: `|1200·log2(f/f0)| < 1` c en 27,5–2000 Hz y `< 3` c en 2–4,2 kHz. Sustituye a TEST-04.
- [ ] Corpus de 24 acordes (tríadas, 7as, sus, dim7, m7b5, inversiones) para el reconocedor.
- [ ] Analizador de WAV en test: pico, energía no armónica, detección de clicks (salto entre muestras > 8 σ) y DC.

**P0.3 Corpus de ida y vuelta musical (`test/golden_notation/`).**
- [ ] 30 piezas mínimas con bemoles, dobles alteraciones, ligaduras entre compases, 6/8, 5/4, 7/8, tresillos, dos voces, transpositores, cambio de tempo y canal 10.
- [ ] Ida y vuelta MusicXML→Score→MusicXML, MIDI→Score→MIDI y ABC→Score→ABC, con comparación semántica.
- [ ] Validación XSD de MusicXML 4.0 offline: el XSD se versiona en `test/fixtures/`.
- [ ] Se aceptan inicialmente como `skip` con referencia al ID. Cada fase los activa (TH-59, Q-01).

**P0.4 CI (CI-01, TEST-01, TEST-05, MCP-28, MCP-29).**
- [ ] Matriz `ubuntu / windows / macos`.
- [ ] Jobs `flutter build linux|windows|macos|apk|ios --no-codesign`.
- [ ] `dart format --set-exit-if-changed`.
- [ ] Cobertura regenerada en CI con umbral inicial del 70 % (sube por fase).
- [ ] `integration_test` con `xvfb-run`.
- [ ] Compilar `dart build cli` del servidor MCP y ejecutar un e2e real con `Process.start`.
- [ ] Borrar `coverage/` local obsoleto.

**P0.5 Test de arquitectura basado en grafo (ARCH-07).**
- [ ] Reemplazar las regex por un análisis del grafo de imports con allowlist explícita.
- [ ] Inicialmente reporta las SCC (ARCH-02) como deuda conocida sin fallar.
- [ ] Falla ante cualquier **nueva** violación.

**P0.6 Seguridad que puede dañar datos.**
- [ ] MCP-01: `--workspace` obligatorio o default en `getApplicationSupportDirectory()/mcp_workspace`; rechazar `/` y `$HOME`.
- [ ] MCP-02: `WorkspacePathGuard` único en `lib/mcp/` (canonicalizar con `resolveSymbolicLinksSync()`, rechazar symlink en el último componente) que reemplaza los 13 resolvers. Tests con `Link`.
- [ ] SEC-03: cargar la librería nativa solo desde rutas del bundle.
- [ ] SEC-02: inflado acotado en `pdf_score_parser` (reutilizar `_BoundedByteAccumulatorSink`).
- [ ] SEC-04: helper `atomicWrite` (tmp + flush + rename + fsync del directorio + `.bak`) usado por proyectos, file system y settings.
- [ ] SEC-08: cuarentena `.corrupt-<ts>`, parseo escalar tolerante y `schemaVersion`.
- [ ] SEC-10: no pisar el destino en `movePath`; papelera `.trash`.
- [ ] SEC-07: confinamiento de rutas activo en GUI y headless.

**P0.7 Endurecimiento del analizador (DEP-02).**
- [ ] `strict-casts`, `strict-inference`, `strict-raw-types`, `discarded_futures`, `avoid_dynamic_calls`.
- [ ] Corregir progresivamente por directorio: los 425 casts y los 33 `catch (_)`.

### Fase P1 — Estabilidad y Rendimiento (eliminar el lag)

**P1.1 Desacoplar la telemetría de audio del árbol de widgets (UI-01, UI-02, UI-05, UI-15, UI-20).**
- [ ] `TunerViewModel` deja de llamar `notifyListeners()` desde los callbacks de audio.
- [ ] Nuevo `AcousticTelemetryBus` con `ValueNotifier`s por canal (pitch, rms, clarity, chord, spectrum). Coalescencia a un solo publish por frame con `SchedulerBinding.scheduleFrameCallback`.
- [ ] Migrar los 15 `context.watch<TunerViewModel>()` a `select`/`Selector` por campo.
- [ ] `MainAppShell`: mapas de shortcuts `static`/`late final`; bind de adaptadores una sola vez (guarda `identical`); eliminar los datos vocales falsos.
- [ ] Gate: test de widget que cuenta los builds del shell durante 1 s de frames sintéticos, con ≤ 1 build.

**P1.2 Pestañas ocultas inertes (UI-04, UI-22, DSP-32, SYN-46).**
- [ ] `TickerMode(enabled: i == current)` sobre cada hijo del `IndexedStack`.
- [ ] El strobe detiene el controller en silencio y repinta con `repaint:` en lugar de `setState`.
- [ ] Timers de VU arrancados solo con señal.

**P1.3 Sacar el cómputo pesado del isolate de UI (UI-03, UI-06, UI-07, UI-11, DSP-07, DSP-22, SEC-06, SYN-27, SYN-36).**
- [ ] El análisis de acordes y croma se mueve al isolate DSP con ventana de ≥ 4096, una sola FFT reutilizada y el sample rate real.
- [ ] El spectrogram y el voicing consumen resultados, no muestras: `analyzeAsync` ya existe.
- [ ] `real_sheet_music_painter`: capa estática cacheada en `Picture` + `RepaintBoundary` + overlay dinámico; caché de `TextPainter`.
- [ ] Memorizar `compareTakes`. PDF, unzip y SF2 en `Isolate.run`. Timeline del vault renderizado en isolate con caché.

**P1.4 Robustez del pipeline de captura (DSP-17, DSP-18, DSP-19, DSP-20, DSP-21, DSP-29, DSP-34, UI-13).**
- [ ] `startCapture` propaga el permiso denegado. `Isolate.spawn` con `onError`/`onExit`, timeout y completer cancelable.
- [ ] `TransferableTypedData` directo al worker; eliminar el ring buffer sin lector; buffers preasignados en MPM (memoria determinista, DoD §2.2).
- [ ] Corregir el desplazamiento de la ventana deslizante; restar la media de la ventana; sanear NaN.
- [ ] Leer y validar el sample rate efectivo del dispositivo.

**P1.5 Correcciones de precisión de bajo coste (DSP-01, DSP-16, DSP-26, DSP-28, DSP-30, DSP-33).**
- [ ] Peak-picking del MPM sobre la altura interpolada (cierra el error de octava A7–C8).
- [ ] Margen de ±1 semitono en los extremos del rango.
- [ ] Corregir Werckmeister III; contrastar IV con fuente primaria (DSP-27).
- [ ] Un único default de `anchorA4`; DC blocker derivado de `fs`; timestamp en el centro de la ventana.

**P1.6 Latencia del pitch (DSP-03, DSP-05, DSP-06).**
- [ ] NSDF por FFT (Wiener-Khinchin) en C con pffft, accesible por el bridge FFI **dentro** del isolate. Fallback Dart con FFT equivalente.
- [ ] Ventana adaptativa al rango del instrumento (2048 para guitarra y voz, 4096 solo bajo 55 Hz) y hop de 256–512.
- [ ] Política de descarte de backlog.
- [ ] Spike `docs/spikes/002_pitch_latency_by_platform.md` con mediciones reales (DSP-04, DOC-02).

**P1.7 MCP sin bloqueo (MCP-03, MCP-04, MCP-30, SEC-13).**
- [ ] Despacho concurrente con `CancelToken` por id; honrar `notifications/cancelled`; `notifications/progress`.
- [ ] Render en `Isolate.run`; tope de compases; paginación de `tunner://score/active`; tope de bytes por respuesta y por frame.
- [ ] `runZonedGuarded`.

**P1.8 Ciclo de vida y fallos alcanzables (SYN-23, SYN-39, SYN-54, UI-10, UI-14, UI-16, UI-17, UI-18, SEC-01, SEC-14, ARCH-06 parcial).**
- [ ] DJ siempre construido por `root.createDjConsoleViewModel()`; no liberar dependencias inyectadas; `ownsEngine` solo con `isolated()`.
- [ ] `await` en `savePersistedState`; guardas de rango y NaN.
- [ ] Dispatcher de `.tunner` por magic bytes con error visible.
- [ ] Eliminar el `TunerViewModel()` estático de `rack_unit_card`.

### Fase P2 — Verdad: Cero Placebo, Cero Datos Inventados

Regla: toda función que no hace lo que su UI afirma se **conecta** o se **oculta** con la etiqueta "no disponible". Ninguna se deja simulando.

- [ ] UI-08: selección de algoritmo DSP (MPM/YIN), FPS y precisión conectados al worker y al painter, u ocultos.
- [ ] UI-09: LED y estado del motor enlazados al estado real; eliminar "Comprobar Actualizaciones".
- [ ] SYN-21, SYN-22: decodificar los tracks reales del DJ (BPM, duración y waveform reales vía `loadTrackWithBeatTrackingAsync`); prohibir `generateDemoGroove` fuera del modo demo explícito.
- [ ] SYN-20: etiquetar EQ, filtro y FX del DJ como "solo grabación" hasta P4.
- [ ] SYN-17: ocultar REC master, EQ y compresor del master hasta P4.
- [ ] SYN-02: renombrar el banco integrado como "Procedural …" hasta P4.
- [ ] SYN-32, SYN-44: renombrar la "separación de stems" como "EQ de bandas" y el "HRTF" como "Panorama binaural simple".
- [ ] MCP-15, MCP-18, MCP-27: el modo headless devuelve `isError` o `simulated:true`; el PDF exige sesión real; el silencio devuelve "indeterminado"; validar RIFF.
- [ ] SYN-24: BPM tracker con autocorrelación normalizada, interpolación y prior en 120.
- [ ] Documentación (DOC-01 a DOC-06): métricas del README y de RELEASE_NOTES generadas por script; retirar "sub-10 ms", "±0,1 c", "SIMD/Rust" y "Web" hasta que se verifiquen.

### Fase P3 — Núcleo de Teoría Musical (bloqueante del MCP-compositor)

Nuevo paquete de dominio puro `lib/core/domain/theory/`. El destino final es `packages/tunner_core` (D-5).

**P3.1 Primitivas (TH-01, TH-03, TH-57, TH-58).**
- [ ] `SpelledPitch(step, alter[-2..+2], octave[-1..9])` con `midi`, `frequency(a4, temperament)`, parseo SPN, solfeo latino y alemán (H/B); el error es explícito y nunca cae a C4.
- [ ] `Interval(diatonicSteps, semitones)` con calidad (P, M, m, A, d, AA, dd).
- [ ] `Key(tonic, mode)` con los 7 modos y menores armónica y melódica; `fifths`; `spell(pitchClass)`.
- [ ] `Scale`, `ChordSymbol(root, quality, extensions, alterations, bass)` con parser de cifrado ("Cmaj7/E", "F#m7b5", "Bb13#11") y números romanos (`V7/ii`, `ii°`, `bVII`).
- [ ] Un **único** conversor canónico; los 11 conversores duplicados se eliminan y redirigen a él (TH-58).
- [ ] Documentar las fórmulas (AGENTS §5.3): `f = a4·2^((midi−69)/12)`, deletreo diatónico `letter = (tonicLetter + degree) mod 7`, `alter = semitonos − semitonosNaturales(letter)`.

**P3.2 Tiempo (TH-02, D-4).**
- [ ] `ppq = 960` (divisible por 2, 3, 4, 5, 6, 8, 10, 12, 15, 16 y 32).
- [ ] `Duration(base, dots[0..2], tuplet?)`.
- [ ] `TimeSignature` con aditivos (3+2+2/8) y pulso explícito (negra con puntillo en compuestos).
- [ ] `TempoMap`, `KeyMap`; anacrusa.
- [ ] Función única `ticksToMs(tick, tempoMap)` usada por el metrónomo, el playback, la transcripción y el MIDI (DSP-11, DSP-12, SYN-15).
- [ ] Migración del `HierarchicalScore` actual: `ticks16 × 60 = ticks960`. Migrador de proyectos con `schemaVersion`.

**P3.3 Modelo de canción completa.**
- [ ] `Part{id, instrumentId, gmProgram, bank, channel, staves[{clef}], transposition: Interval, range}`.
- [ ] `Note{pitch: SpelledPitch?, duration, voice, tie{start, stop}, velocity, dynamic, articulations[], slur, lyric[], grace}`.
- [ ] `Measure` validado **por voz**.
- [ ] `Section/Form` (repeticiones, voltas, D.C./D.S./Coda), `ChordTrack`, `Metadata`, mapa de percusión GM.

**P3.4 Corregir los consumidores sobre el nuevo núcleo.**
- [ ] TH-39, TH-40: generador de ejercicios con deletreo diatónico y armadura.
- [ ] TH-41, TH-42: reconocedor de acordes con vocabulario ampliado, detección del bajo e inversiones, y nombres deletreados.
- [ ] TH-44 a TH-47: transposición por intervalo; armadura transpuesta; viola en clave de Do; claves de tenor y Sol-8; una sola fuente de transposición.
- [ ] TH-48, TH-50: transposición del editor por intervalo; división con ligadura.
- [ ] TH-29, TH-30: playback con el codec canónico y registro de voces activas por (voz, pitch).
- [ ] TH-51, TH-52: desplazamiento de octava por frase; armonización por grados diatónicos.
- [ ] TH-43, TH-61.

### Fase P4 — Motor de Audio Nativo y Estudio con Instrumentos Reales

ADR obligatorio previo (D-1, D-2, D-3).

**P4.1 `native/engine/` (C, compilado con Native Assets para las 5 plataformas).**
- [ ] miniaudio full-duplex.
- [ ] Grafo pull-based: fuentes → pistas → buses → master. Ganancia en dB con rampas por muestra; paneo de potencia constante; sends; mute y solo.
- [ ] Limitador con look-ahead **solo** en el master.
- [ ] Comandos Dart→C por cola SPSC lock-free; medidores C→Dart por memoria compartida leída a vsync. Cero allocations en el callback.

**P4.2 Secuenciador sample-accurate.**
- [ ] Reproduce el `Score` del núcleo P3 con el `TempoMap`.
- [ ] El metrónomo es una fuente más del grafo, en la misma línea de tiempo y sin jitter (DSP-13, SYN-19, SYN-15).
- [ ] Transporte único play/pause/seek/loop sample-accurate (TH-56, SYN-29).

**P4.3 Instrumentos.**
- [ ] TinySoundFont con el banco GM elegido (D-3): bancos 0 y 128, capas, estéreo, generadores conformes a la especificación. Cierra SYN-05 a SYN-10 y SYN-35.
- [ ] El banco procedural se conserva corregido: fase por parcial, bucles de periodo exacto, PolyBLEP. Cierra SYN-03, SYN-04, SYN-11, SYN-47, SYN-48, SYN-49, SYN-50.
- [ ] Render offline con la **misma** ruta de código que el vivo, en pool dedicado (SYN-37), con stems por parte real (SYN-14, MCP-14) y export WAV 16, 24 o 32 float (SYN-51, SYN-55).

**P4.4 Retirar `audioplayers` de las rutas de tiempo real (SYN-18, SYN-19, SYN-38, SYN-40).**
- [ ] Se conserva solo como reproductor de previsualización de archivos, si se decide.

**P4.5 Efectos y DJ sobre el grafo.**
- [ ] Filtros con estado persistente (SYN-25), EQ y compresor reales del master (SYN-17), FX del DJ audibles (SYN-20).
- [ ] Remuestreo sinc con ventana (SYN-33, SYN-41); time-stretch WSOLA (SYN-28).
- [ ] Reverb de 8 combs + 4 all-pass (SYN-42); convolución particionada por FFT (SYN-43).
- [ ] `loop:false` por defecto (SYN-30).

**P4.6 Grabación real.**
- [ ] REC master desde el bus (SYN-17); toma del usuario incluida en el export (SYN-16); mixdown del vault con sample rate y recorte (SYN-26).
- [ ] Reactivar las funciones ocultadas en P2.

### Fase P5 — Formatos de Intercambio y Notación Profesional

- [ ] MusicXML: TH-04 a TH-14 y MCP-13. Altura por `step`/`alter`; `<transpose>`; `<time-modification>`; `tie start/stop`; orden XSD; partición métrica en figuras ligadas; algoritmo de alteraciones por compás; clave e instrumento por parte; `<harmony>`; `<mode>`; tempo map; `.mxl`.
- [ ] MIDI: TH-15 a TH-25. Ordenación estable con prioridad (meta < PC < off < on); ligaduras fusionadas; velocity y dinámica; modo; EOT de compás; import de tempo map; indexación (canal, pitch) con FIFO; una parte por pista; canal 10 como percusión; ligadura en la barra; meta 0x59; tresillos; UTF-8.
- [ ] ABC: TH-26 a TH-28.
- [ ] Notación: TH-31 a TH-38.
  - Bravura (OFL) con TextPainter y metadata de anclajes (ARCH-08).
  - Algoritmo de alteraciones; tabla de figuras y puntillos.
  - Agrupación de barras según la métrica; plicas hasta la barra; ligadura a la siguiente nota de igual altura y voz; plica por voz y por acorde.
- [ ] OMR mínimo: clave, armadura y compás (TH-60).
- [ ] Gate: el 100 % del corpus P0.3 está activo y en verde.

### Fase P6 — MCP-Compositor

Prerrequisitos: P3, P4 y P5. ADR del paquete `tunner_mcp` (D-5).

**P6.1 Protocolo.**
- [ ] Negociar la versión estable vigente del spec MCP (MCP-08); `structuredContent` + `outputSchema` (MCP-09).
- [ ] Validador de `inputSchema` en el registry (MCP-10); fallos de ejecución como `isError` (MCP-11).
- [ ] `annotations` readOnly/destructive; `resource_link` con mimeType para los binarios (MCP-31).
- [ ] Ciclo de vida (MCP-20 a MCP-24); retirar o integrar el IPC bridge con token (MCP-26).
- [ ] Paquete Dart puro sin hooks de Flutter (MCP-06, D-5).

**P6.2 `ScoreSession` central en `TunnerHeadlessFacade` (MCP-12, MCP-25).**
- [ ] Varias partituras por `scoreId`; historia undo/redo única.

**P6.3 Perfil `--toolset=composition` (MCP-16).**
- [ ] Unas 13 tools con cada parámetro descrito; las unidades se expresan en figuras musicales y no en ticks.
- [ ] Modo estricto por defecto, sin fallbacks (MCP-05).

| Tool | Entrada esencial | Salida |
|---|---|---|
| `tunner_project_new` | `title, tempoBpm, meter ("6/8", "3+2+2/8"), key{tonic, mode}` | `scoreId` |
| `tunner_part_add` | `scoreId, instrumentId` (catálogo), `staves, clef` | `partId` + rango validado |
| `tunner_notes_write` | `events[{bar, beat, pitch \| null, duration ("1/4"), dots, tuplet{3:2}, velocity, dynamic, articulation, tieToNext, lyric}]` | Errores por evento, nunca correcciones silenciosas |
| `tunner_chords_write` | `progression[{bar, beat, symbol ("Cmaj7/E", "V7/ii")}]` | `<harmony>` validado con la teoría de P3 |
| `tunner_harmonize` | `melodyPartId, targetPartId, style (chorale_satb, block, alberti, waltz, arpeggio, bass), voiceLeading{avoidParallels, maxLeap}` | Voces reales insertadas (MCP-07) |
| `tunner_groove_generate` | `partId, pattern (root_fifth, walking, rock_8, bossa, waltz…), bars` | Bajo y batería (canal 10) |
| `tunner_score_query` | `bars, format (json_compact, abc, roman_analysis)` | Paginado |
| `tunner_score_validate` | `checks [meter, ranges, voice_leading, spelling]` | Diagnóstico musical |
| `tunner_render` | `targets [musicxml, midi, wav, pdf, abc], wav{sampleRate, bitDepth, stems}` | Async con progreso; `resource_link` por archivo |
| `tunner_play` / `tunner_stop` | `scoreId, fromBar, loop` | La app **ejecuta** la partitura en el motor P4 |
| `tunner_transcribe_audio` | `path, hint (voice, hum, whistle, instrument), estimateTempo, estimateKey, allowTriplets` | `scoreId` + notas con confianza (P7) |
| `tunner_import` | `path, format` | `scoreId` |
| `tunner_undo` / `tunner_redo` / `tunner_session_list` | `scoreId` | — |

**P6.4 Prompts MCP de flujo compositivo.**
- [ ] "Componer canción" (forma → progresión → melodía → arreglo → render).
- [ ] "Armonizar mi melodía".
- [ ] "De tarareo a arreglo".

**P6.5 Sincronización con la GUI.**
- [ ] El agente compone y el usuario lo ve y lo edita en la app en vivo, con el mismo `ScoreSession`.
- [ ] Integrar en la GUI el puente IPC con token (MCP-26).

### Fase P7 — Del Tarareo a la Partitura

- [ ] Pipeline único que reemplaza `transcribe_wav` y `vocal_wav_to_score` (MCP-19).
  - Detección de onsets (spectral flux + caída de energía).
  - f0 con pYIN o MPM-FFT.
  - Segmentación con re-articulación de notas repetidas.
- [ ] Estimación de tempo y tonalidad.
- [ ] Cuantización por onsets absolutos sobre la rejilla PPQ 960, con tresillos opcionales (DSP-08).
- [ ] Hop fijo en un Isolate por bloques (DSP-09); FIR antes de diezmar (DSP-10).
- [ ] Asignación correcta del `dt` (DSP-24); `a4Ref` propagado (DSP-23); padding RIFF (DSP-31).
- [ ] Confianza por nota, para que el LLM pida confirmación en tramos dudosos.
- [ ] PSOLA corregido (DSP-25) para comparar la voz con la partitura.
- [ ] Gate: corpus de 20 tarareos sintéticos y 10 reales con F1 de onsets ≥ 0,9 y altura correcta ≥ 95 %.

### Fase P8 — Arquitectura y Deuda (continua, en paralelo desde P1)

- [ ] ARCH-02: shared kernel `core/music_domain`; romper las SCC; extraer `packages/tunner_core` (D-5).
- [ ] ARCH-03 a ARCH-06: eliminar el service locator, los singletons `factory` y los fallbacks concretos en presentation; inyectar `root.patchbayService`.
- [ ] ARCH-09: mover la infraestructura y los Isolates del dominio a `data/`.
- [ ] ARCH-10 y god classes: atomizar por caso de uso; objetivo de ninguna clase > 700 LOC fuera de los painters. Prioridad: `tuner_viewmodel`, `main_app_shell`, `composition_notation_workspace_view`, `dj_console_view_model` y los módulos MCP de más de 1000 LOC.
- [ ] SEC-05, SEC-09, SEC-11, SEC-12, SEC-15: versión de esquema y migradores del paquete; directorio de soporte de la app; topes de lectura; decoder de audio empaquetado (MP3/AAC/FLAC por FFI) en lugar de ffmpeg externo.
- [ ] TEST-02, TEST-03: tests de E/S crítica con `Directory.systemTemp`; reemplazar los tests de humo por aserciones de estado.
- [ ] DEP-01: subir las versiones menores; evaluar `record 7` y `xml 7` en una rama.
- [ ] HYG-01, HYG-02: `.so` generado en `build/`; eliminar `TUNER/lib`; un único `AGENTS.md`.
- [ ] DOC-07: spikes de TD-PSOLA, OMR, reverb y motor nativo con benchmarks.

---

## 4. Estrategia de Rollback

- **Punto de restauración Git:** `c6a89e4`. Cada fase vive en su rama `audit2/pN-*` y se integra por PR con CI verde.
- **Feature flags** (en `AppUserSettings`, sin red):
  - `useNativeAudioEngine` (P4): fallback a `audioplayers` mientras se estabiliza en cada plataforma.
  - `useTheoryCoreV2` (P3): lectura dual con migrador reversible; se conserva el formato anterior durante 2 versiones.
  - `mcpToolsetProfile` (P6): `legacy` o `composition`.
- **Datos del usuario:** todo migrador de `schemaVersion` escribe antes un `.bak` (P0.6). Ninguna fase puede romper la apertura de proyectos v1.0.

---

## 5. Criterios de Aceptación (Definition of Done)

### 5.1 DoD común a todas las fases
- [ ] Código adherido a [AGENTS.md](../../../AGENTS.md); `flutter analyze` sin hallazgos con el perfil strict de P0.7.
- [ ] Cero busy-waiting; cero `notifyListeners` a frecuencia de audio; cero allocations por muestra en rutas real-time.
- [ ] Tests al 100 % en verde en la matriz de CI (3 SO); cobertura ≥ umbral de la fase (P0: 70 %, P3: 80 % en `core/domain/theory`, P4: 75 % en el engine, verificado con tests C).
- [ ] Corpus de verdad acústica (P0.2) y musical (P0.3) en verde para los IDs cerrados.
- [ ] ADR, casos de uso y documentación técnica redactados (§6).
- [ ] Ningún hallazgo cerrado sin un test que lo reproduzca antes de la corrección (*test-first* por ID).
- [ ] Aprobación explícita del creador.

### 5.2 Gates por fase

| Fase | Gate verificable |
|---|---|
| P0 | `grep FLUTTER_TEST lib/` vacío; CI con matriz y e2e MCP real; escape por symlink bloqueado por test; escritura atómica probada con un kill a mitad de escritura |
| P1 | ≤ 1 build del shell por segundo de audio; DevTools sin frames > 16 ms durante 60 s con el analizador de acordes activo (Linux desktop + Android de gama media); 0 errores de octava en el corpus; ping MCP < 50 ms con un render en curso |
| P2 | Inventario de funciones de la UI: cada una está "real" u "oculta"; ninguna simulada |
| P3 | Deletreo correcto de las 30 tonalidades × 7 modos; transposición de los 8 instrumentos transpositores; ≥ 95 % del corpus de acordes |
| P4 | Jitter del metrónomo p99 ≤ 1 ms medido por loopback; 0 clicks en el corpus de render; 128 programas GM + percusión en las 5 plataformas |
| P5 | Corpus de ida y vuelta al 100 % y MusicXML validado contra el XSD |
| P6 | Escenario e2e: un agente crea una canción de 16 compases en Bb mayor con melodía, cifrado, armonización SATB, bajo y batería; la renderiza a MusicXML, MIDI y WAV estéreo con instrumentos GM y la app la reproduce. La salida pasa `tunner_score_validate` |
| P7 | Corpus de tarareo con F1 ≥ 0,9 y altura ≥ 95 % |
| P8 | SCC de dominio = 0; ninguna clase > 700 LOC (fuera de los painters); test de arquitectura sin allowlist de deuda |

---

## 6. Documentación Obligatoria Asociada (AGENTS.md §1.4–1.5, §5)

| Fase | ADR | Casos de uso (`docs/02_use_cases/`) | Spikes |
|---|---|---|---|
| P0 | ADR — Corpus de verdad acústica y musical como gate de CI; ADR — `WorkspacePathGuard` y escritura atómica | — | — |
| P1 | ADR — `AcousticTelemetryBus` y coalescencia por vsync; ADR — NSDF por FFT y ventana adaptativa | — | 002 latencia de pitch por plataforma |
| P3 | ADR — Núcleo de teoría `SpelledPitch/Interval/Key`; ADR — PPQ 960 y migración de proyectos | UC — Escribir partitura deletreada en cualquier tonalidad y modo | 003 deletreo y reconocimiento de acordes |
| P4 | ADR — Motor nativo miniaudio + grafo pull; ADR — TinySoundFont y banco GM | UC — Reproducir partitura en el estudio con instrumentos; UC — Exportar mezcla y stems | 004 jitter y latencia del motor nativo |
| P5 | ADR — Tipografía Bravura/SMuFL | UC — Ida y vuelta MusicXML/MIDI sin pérdida | — |
| P6 | ADR — Paquete `tunner_mcp` y perfil de composición | UC — Componer canción vía agente MCP; UC — Armonizar melodía vía MCP | — |
| P7 | ADR — Pipeline unificado de transcripción | UC — Tararear y obtener partitura | 005 F1 de onsets y precisión de altura |

---

## 7. Preguntas Abiertas para el Creador

Las decisiones D-1 a D-6 de [DOC-AUDIT-2026-002 §9](../05_audits/2026-11-29_auditoria_forense_integral_v2.md) requieren aprobación antes de P3/P4/P6. Además:

1. **Tamaño del instalador:** un banco GM de calidad pesa entre 30 y 150 MB. ¿Se incluye en el instalador o se descarga opcionalmente una sola vez y luego funciona offline?
2. **Prioridad entre P3 y P4:** son paralelizables. Si hay un solo ejecutor, ¿primero la teoría (partituras correctas) o el motor (que suene bien)?
3. **Compatibilidad:** ¿hay usuarios con proyectos `.tunner` v1.0 que deban abrirse sin pérdida, o puede romperse el formato con migración?
