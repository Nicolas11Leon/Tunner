# Especificacion Tecnica: Descarga de Computo Pesado a Isolates y Cache de Renderizado

## Metadatos del Documento

- **ID del Documento:** `DOC-PERF-2026-107`
- **Titulo Oficial:** `Offload de Computo Pesado a Isolates Secundarios, Lectura Vectorizada SF2 y Cache de Comparacion y Timeline WAV`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-11-30`
- **Ultima Modificacion:** `2026-11-30` (B4: conexion a produccion)
- **Fase Asociada:** `Fase P1 (Estabilidad y Rendimiento - A2-US-1.7 / Issue #316)`
- **Autor / Revisor Principal:** `Equipo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define la arquitectura y los contratos para mover cinco cargas CPU-intensivas fuera del hilo principal de Flutter (`UI Isolate`) mediante `Isolate.run`, lectura binaria alineada de muestras PCM (`Int16List.view`), suscripciones selectivas (`context.select`) y memorizacion determinista de resultados. El objetivo es garantizar tiempos de frame por debajo del presupuesto de 16 ms durante exportacion de PDFs, importacion de paquetes `.tunner`, carga de bancos SoundFont SF2, comparacion espectral de tomas y reproduccion/scrubbing del timeline multimedia.

---

## 2. Contexto del Problema y Justificacion Tecnica

### 2.1 Planteamiento del Problema
En `DOC-AUDIT-2026-002` se documentaron cinco cuellos de botella de latencia en el hilo principal:
1. **`UI-11`:** La generacion del PDF pedagogico y de partitura se ejecutaba de manera sincrona en el hilo UI, y `PedagogicalReportModal` utilizaba `context.watch<TunerViewModel>()`, reconstruyendo el formulario completo en cada notificacion del ViewModel.
2. **`SEC-06`:** La descompresion DEFLATE y verificacion SHA-256 de archivos `.tunner` de hasta 250 MB se ejecutaba de forma sincrona en `TunerViewModel.importProjectFromTunnerBytes`, provocando bloqueos prolongados (ANR).
3. **`SYN-36`:** `Sf2Parser._parseSdtaList` iteraba muestra a muestra con `ByteData.getInt16` y `SoundFontSynthesizerService.loadSoundFontFromBytes` corria de forma sincrona, bloqueando UI/MCP al cargar SoundFonts grandes (p. ej. 140 MB).
4. **`UI-07`:** `SpectralComparatorModal` invocaba `compareTakes` dentro de `build()`, `SpectralComparisonResult` carecia de `==`/`hashCode` y `SpectralComparatorPainter.shouldRepaint` siempre retornaba `true`, recalculando y repintando en cada tick de reproduccion.
5. **`SYN-27`:** `MediaVaultViewModel._syncLiveAudioPlayback` regeneraba el mixdown WAV completo en el hilo UI en cada `play` o `seekPlayheadMs`, ademas de decodificar y re-codificar porciones de forma sincrona.

### 2.2 Fundamento Tecnico
- **Presupuesto de Frame (60/120 FPS):** A 60 Hz el presupuesto por frame es $T_{\text{frame}} = \frac{1000\text{ ms}}{60} \approx 16.67\text{ ms}$. Cualquier operacion CPU-bound que exceda este umbral en el Isolate raiz produce perdida de frames.
- **Muestreo Binario SF2 (Little-Endian 16-bit PCM):** En arquitecturas little-endian (`Endian.host == Endian.little`), un chunk `smpl` de longitud $2N$ bytes cuyo desplazamiento absoluto en el `ByteBuffer` subyacente cumple `bufferOffset % 2 == 0` admite una vista tipada `Int16List.view(buffer, bufferOffset, N)` en tiempo $O(1)$ sin conversion byte a byte. Cuando `bufferOffset` es impar o la entrada esta truncada, se copia el rango valido con `Uint8List.setRange` sobre un buffer recien asignado (alineado a palabra) y se interpreta mediante `Int16List.view`, garantizando paridad bit-exacta y seguridad ante `RangeError`/`ArgumentError`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Requerimientos
- **REQ-01 (`UI-11`):** `PedagogicalReportModal` debe suscribirse exclusivamente a las metricas resumidas necesarias usando `context.select` y generar el PDF de forma asincrona en `Isolate.run`. `ScoreEditorController` y `TunerViewModel` deben exponer variantes `Async` no bloqueantes.
- **REQ-02 (`SEC-06`):** `TunnerPackageCodecService.decodePackageAsync` y `TunerViewModel.importProjectFromTunnerBytesAsync` deben ejecutar la descompresion ZIP y verificacion SHA-256 en `Isolate.run`, manteniendo la capacidad de manejar paquetes configurados hasta 250 MB sin bloquear timers en el Isolate principal.
- **REQ-03 (`SYN-36`):** `Sf2Parser` debe decodificar el sub-chunk `smpl` con `Int16List.view` en offsets alineados y fallback seguro en offsets impares o arquitecturas big-endian, permaneciendo 100% en Pure Dart sin importar `dart:isolate`. `SoundFontSynthesizerService.loadSoundFontFromBytesAsync` debe ejecutar `Sf2Parser.parse` en `Isolate.run`.
- **REQ-04 (`UI-07`):** `SpectralComparisonPoint` y `SpectralComparisonResult` deben implementar `==` y `hashCode` por valor. `SpectralComparatorModal` debe memoizar la comparacion por `(takeA.id, takeB.id)` y huella de pistas, calcular en `Isolate.run` fuera de `build()`, y `SpectralComparatorPainter.shouldRepaint` debe devolver `false` cuando sus entradas no cambian.
- **REQ-05 (`SYN-27`):** `MediaVaultViewModel` debe cachear el mixdown WAV del timeline renderizado en `Isolate.run`, invalidando la cache unicamente ante cambios en pistas, estado mute/solo, volumen o clips/activos, evitando resintesis en `play`, loop o `seekPlayheadMs`.

- **REQ-06 (B4, conexion a produccion):** `InstrumentSoundFontSelectorModal`, `MainAppShell` (importacion `.tunner`) y `SynthDroneMcpModule` (`tunner_sf2_load_bank`) deben invocar exclusivamente `loadSoundFontFromBytesAsync` / `importProjectFromTunnerBytesAsync`, mostrar progreso, manejar errores y no usar `BuildContext` tras un `await` sin comprobar `mounted`. Las variantes sincronas quedan `@Deprecated`.
- **REQ-07 (B4, puerto):** la presentacion ejecuta trabajo pesado unicamente a traves de `IHeavyComputeRunner`; ningun archivo nuevo bajo `presentation/` importa `dart:isolate`.
- **REQ-08 (B4, web):** en plataformas sin Isolates (Flutter web) las rutas asincronas deben seguir funcionando (ejecucion en el mismo hilo).

### 3.2 Casos de Borde y Restricciones
- **Pureza de Dominio (`ARCH-09`):** Ningun archivo bajo `lib/**/domain/` puede importar `dart:isolate`, `dart:io` ni `package:flutter/`.
- **Separacion Presentation -> Data (`ARCH-1`):** Los archivos bajo `lib/**/presentation/` no deben importar directamente archivos bajo `/data/`.
- **Seguridad ante Desalineacion en SF2:** Slices `Uint8List.sublistView(buf, 1)` poseen `offsetInBytes` impar; el parser debe sumar `rawBytes.offsetInBytes + subDataOffset` antes de evaluar paridad de alineacion.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (`lib/**/domain/`)
- `lib/core/concurrency/domain/i_heavy_compute_runner.dart`: puerto `IHeavyComputeRunner` e `InlineHeavyComputeRunner` (B4).
- `lib/features/audio_synthesizer/domain/sf2/sf2_parser.dart`: Lectura vectorizada de muestras `smpl` sin `dart:isolate`.
- `lib/features/practice_recorder/domain/spectral_comparator_service.dart`: Igualdad estructural en `SpectralComparisonPoint` y `SpectralComparisonResult`.

### 4.2 Capa de Infraestructura / Datos (`lib/**/data/`, `lib/**/infrastructure/`)
- `lib/core/packaging/infrastructure/tunner_package_codec_service.dart`: `decodePackageAsync` via `Isolate.run`.
- `lib/features/audio_synthesizer/data/soundfont_synthesizer_service.dart`: `loadSoundFontFromBytesAsync` via `Isolate.run`.
- `lib/features/media_vault/data/timeline_mixdown_isolate_helper.dart`: Mixdown WAV y recorte temporal fuera del hilo UI (`runInBackground`).
- `lib/core/concurrency/infrastructure/isolate_heavy_compute_runner.dart`: `runInBackground` (importacion condicional io/web) e `IsolateHeavyComputeRunner` (B4).

### 4.3 Capa de Presentacion (`lib/**/presentation/`)
- `lib/features/pedagogy_report/presentation/pedagogical_report_modal.dart`: Offload de PDF y `context.select`. (B4: `PedagogicalReportPdfIsolateHelper` retirado de `presentation/`; el PDF se genera via `IHeavyComputeRunner` en `ScoreEditorController`.)
- `lib/features/score_editor/presentation/score_editor_controller.dart`: `exportActiveScoreToPdfAsync` y `exportPedagogicalReportPdfAsync` via `IHeavyComputeRunner` (sin `dart:isolate`).
- `lib/features/tuner/presentation/tuner_viewmodel.dart`: `importProjectFromTunnerBytesAsync` y `exportPedagogicalReportPdfAsync`.
- `lib/features/practice_recorder/presentation/spectral_comparator_modal.dart` y `spectral_comparator_painter.dart`: Cache memoizada por par de tomas, comparacion via `IHeavyComputeRunner` fuera de `build()` y `shouldRepaint` real.
- `lib/features/media_vault/presentation/media_vault_viewmodel.dart`: Cache de mixdown por firma de timeline y slicing asincrono en `Isolate.run`.

---

### 4.4 Frontera de Isolate: copia de entrada y picos de memoria

`Isolate.run(job)` copia al Isolate hijo todo lo que la clausura captura; los `Uint8List` se copian con `memcpy` en el hilo llamador. El resultado regresa con `Isolate.exit`, sin copia. Para una entrada de $N_{in}$ bytes, el pico transitorio del proceso es

$$P_{pico} \approx N_{in} + N_{in} + R$$

donde el segundo sumando es la copia en el Isolate y $R$ el tamano del resultado o de la descompresion en el hijo (para `.tunner`, $R \le$ `maxAllowedDecompressedBytes` = 250 MB).

**Evaluacion de `TransferableTypedData`.** `TransferableTypedData.fromList` copia los bytes en un bloque nativo en el hilo llamador (una `memcpy`); su envio y `materialize` son $O(1)$. El numero de copias en la frontera sigue siendo uno y el pico 2x no cambia, por lo que no aporta beneficio cuando la entrada ya existe como `Uint8List` (caso del selector de archivos y de `readAsBytes`). Solo reduciria el pico si el productor escribiera directamente en la `TransferableTypedData`. Decision: no se introduce; el pico 2x queda documentado.

**Mitigacion futura (deuda D-3):** pasar al Isolate la ruta del archivo y leerlo dentro del Isolate elimina la copia en el hilo principal.

**Mixdown.** `renderWavMixdownAsync` ya no captura `assetsById` completo (que incluye `rawBytes` y `waveformPeaks` de todos los activos de la boveda). `collectReferencedPcm` selecciona solo los `Float64List` de activos referenciados por clips de pistas audibles; los activos sin PCM no se copian.

**Medicion de referencia** (maquina de desarrollo, JIT, payload de audio con patron repetitivo):

| Caso | Tamano | Decode/parseo sincrono | Async (D) | Ticks de 5 ms |
|---|---|---|---|---|
| `.tunner` | 8 MB | 208 ms | 199 ms | 39 |
| `.tunner` | 32 MB | 584 ms | 571 ms | 113 ($L \approx 0.99$) |
| `.sf2` | 8 MB | 7 ms | 14 ms | 1 |
| `.sf2` | 32 MB | menos de 1 ms | 20 ms | 2 |

Hallazgo: con `Int16List.view` el parseo SF2 es casi $O(1)$, de modo que la carga asincrona no reduce el tiempo de hilo principal respecto del parseo sincrono (la copia de entrada es del mismo orden). Se mantiene la ruta asincrona por consistencia con la auditoria y porque bancos con miles de zonas aumentan el costo estructural del parseo (deuda D-4). El beneficio medido y sostenido de B4 corresponde a `.tunner`, PDF, comparador y mixdown.

### 4.5 Derivacion de constantes del mixdown (`timeline_mixdown_isolate_helper.dart`)

| Constante | Valor | Derivacion |
|---|---|---|
| `minMixdownDurationMs` | 1000 ms | Duracion minima del WAV exportado: evita archivos de longitud cero ante timelines casi vacios y garantiza al menos 1 s reproducible. $N_{min} = \lceil 1.0 \cdot f_s \rceil = 44100$ muestras a $f_s = 44100$ Hz. |
| `placeholderClickSeconds` | 0.05 s | Duracion del clic de marcador para clips sin PCM. A 44100 Hz son $0.05 \cdot 44100 = 2205$ muestras. Contiene $0.05 \cdot 440 = 22$ ciclos enteros de 440 Hz, por lo que la ventana termina en un cruce por cero. Menor a 100 ms: se percibe como clic y no como nota. |
| `placeholderClickFrequencyHz` | 440 Hz | La4 de afinacion estandar ($A_4 = 440$ Hz, ISO 16). |
| `placeholderClickPeakAmplitude` | 0.25 | $0.25 = 2^{-2}$, es decir $20 \log_{10}(0.25) = -12.04$ dBFS. Cuatro clics coincidentes suman exactamente 1.0, sin saturar antes del recorte duro. La envolvente es un decaimiento lineal $1 - i/L$. |
| `maxClipGain` | 1.5 | Tope de `track.volume * clip.gain`: $20 \log_{10}(1.5) = +3.52$ dB de empuje maximo sobre ganancia unitaria. El excedente se contiene con el recorte duro. |
| `hardClipLimit` | 1.0 | Rango normalizado de punto flotante $[-1, 1]$ que `WavPcmCodec` cuantiza a 16 bits con escala 32767. |

### 4.6 Plataformas sin Isolates (Flutter web)

`Isolate.run` y `Isolate.spawn` lanzan `UnsupportedError` en web. `runInBackground` selecciona por importacion condicional (`dart.library.js_interop`) una variante web que ejecuta el trabajo en el mismo hilo; el resultado funcional es identico y se pierde unicamente el offload. Los usos directos restantes de `Isolate.run` (deudas D-1 y D-2 del plan `PLAN-P1-PERF-2026-108`) no tienen fallback: `MediaVaultViewModel` y los modulos MCP y de almacenamiento de proyectos. El servidor MCP es un binario AOT de escritorio; `MediaVaultViewModel` queda como excepcion registrada hasta migrarlo al puerto.

### 4.7 Cableado en produccion (B4)

| Punto de entrada | Ruta usada |
|---|---|
| `InstrumentSoundFontSelectorModal._pickAndLoadSoundFont` | `ISoundFontSynthesizerService.loadSoundFontFromBytesAsync` y `LinearProgressIndicator` |
| `MainAppShell._handleOpenFile` (`StudioFileType.project`) | `TunerViewModel.importProjectFromTunnerBytesAsync` y `SnackBar` de progreso y de error |
| `SynthDroneMcpModule._handleSf2LoadBank` | `SoundFontSynthesizerService.loadSoundFontFromBytesAsync` |
| `UniversalMediaIoService.exportTimeline` (mixdown) | `TimelineMixdownIsolateHelper.renderWavMixdownAsync` (ya conectado via `MediaVaultViewModel._renderAndCacheMixdown`) |
| `PedagogicalReportModal` (PDF) | `TunerViewModel.exportPedagogicalReportPdfAsync` y `IHeavyComputeRunner` |

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia de Event Loop Principal:** $< 16\text{ ms}$ en ticks concurrentes durante `decodePackageAsync`, `loadSoundFontFromBytesAsync`, generacion PDF, comparacion espectral y mixdown de timeline.
- **Parseo SF2:** $< 16\text{ ms}$ en banco SF2 mediano con `Int16List.view`.
- **Rebuilds / Recalculos en Reproduccion:** $0$ invocaciones a `compareTakes` al avanzar el playhead en `SpectralComparatorModal`; $0$ resintesis de mixdown al hacer `play`/`seek` sin cambios de clips en `MediaVaultViewModel`.


### 5.1 Metrica anterior (descartada)

Las pruebas SEC-06 y SYN-36 median el hueco maximo entre ticks de `Timer.periodic(2 ms)` y exigian menos de 24 ms y 16 ms. Un unico tiron del planificador del SO o del GC de 30 ms bastaba para fallar aun con el trabajo correctamente descargado (prueba flaky).

### 5.2 Razon de vitalidad del event loop $L$

Procedimiento:
1. **Calentamiento:** `runInBackground` vacio y decode de un paquete pequeno (JIT y pool de Isolates).
2. **Escalado:** medir $T_s$, duracion del decode **sincrono** del mismo payload, y multiplicar el payload por $\min(8, \max(1.5, 400\,\text{ms} \cdot 1.25 / T_s))$ hasta $T_s \ge 400$ ms (tope 128 MB; se exige $T_s \ge 300$ ms). 400 ms equivale a 25 presupuestos de frame de 16 ms.
3. **Heartbeat:** `Timer.periodic(5 ms)` cuenta $N_{obs}$ ticks durante la operacion asincrona de duracion $D$.
4. **Esperado:** $N_{esp} = D / 5\,\text{ms}$.
5. **Aserciones:** $L = N_{obs} / N_{esp} \ge 0.5$ para la ruta asincrona; control sincrono con $L < 0.2$ para demostrar que la metrica discrimina.

Derivacion de los umbrales. Si el event loop estuvo bloqueado un tiempo total $B$ dentro de $D$, se pierden aproximadamente $B / 5\,\text{ms}$ ticks (los temporizadores periodicos no emiten rafagas de recuperacion), de modo que $L \approx 1 - B/D$.
- Bloqueo real (decode sincrono): $B \approx D$, luego $L \approx 0$ a $0.1$.
- Jitter aislado de $J = 70$ ms sobre $D \ge 400$ ms: $L \ge 1 - 70/400 = 0.825$, es decir, cuesta como maximo $0.18$.
- Umbral $0.5$: tolera hasta $B = 0.5 D$ de bloqueo total (200 ms sobre 400 ms), muy por encima del jitter plausible y muy por debajo de un bloqueo real.

Valores medidos: control sincrono $L = 0.000$; `decodePackageAsync` $L = 0.978$ a $0.984$; `importProjectFromTunnerBytesAsync` $L = 0.968$ a $0.970$ ($T_s$ de 414 a 592 ms, payload de 27 a 39 MB).

Limite de la metrica: es significativa solo si el trabajo sincrono es largo. Para SF2 con `Int16List.view` el parseo es casi instantaneo (seccion 4.4); por eso SYN-36 verifica paridad bit a bit y la conexion a la ruta asincrona se prueba por inspeccion de llamadas (`b4_*_async_test.dart`), no por $L$.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] `test/core/performance/a2_us_1_7_heavy_compute_isolate_offload_test.dart` (SEC-06 con la metrica $L$)
- [ ] `test/core/concurrency/b4_heavy_compute_runner_test.dart`, `test/features/audio_synthesizer/b4_soundfont_modal_async_load_test.dart`, `test/features/navigation/b4_main_shell_project_import_async_test.dart`, `test/mcp/modules/b4_mcp_sf2_load_bank_async_test.dart`, `test/features/media_vault/b4_timeline_mixdown_pcm_pruning_test.dart`, `test/features/practice_recorder/b4_spectral_modal_runner_test.dart`
- [ ] `test/core/architecture/` (limites Clean Architecture y modo strict)
- [ ] `test/features/pedagogy_report/`, `test/features/practice_recorder/`, `test/features/media_vault/`, `test/features/audio_synthesizer/`
- [ ] `flutter analyze --no-pub` sin hallazgos y `dart format --output=none --set-exit-if-changed` limpio.

---

## 7. Referencias Tecnicas y Bibliografia

1. *SoundFont Technical Specification 2.04 (RIFF/sfbk `smpl` PCM 16-bit little-endian).*
2. *Dart 3 `dart:isolate` (`Isolate.run`, `Isolate.exit`, `TransferableTypedData`) & `dart:typed_data` (`Int16List.view`) Documentation.*
3. *DOC-AUDIT-2026-002: Hallazgos `UI-07`, `UI-11`, `SEC-06`, `SYN-27`, `SYN-36`.*
