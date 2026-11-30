# Especificacion Tecnica: Descarga de Computo Pesado a Isolates y Cache de Renderizado

## Metadatos del Documento

- **ID del Documento:** `DOC-PERF-2026-107`
- **Titulo Oficial:** `Offload de Computo Pesado a Isolates Secundarios, Lectura Vectorizada SF2 y Cache de Comparacion y Timeline WAV`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-11-30`
- **Ultima Modificacion:** `2026-11-30`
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

### 3.2 Casos de Borde y Restricciones
- **Pureza de Dominio (`ARCH-09`):** Ningun archivo bajo `lib/**/domain/` puede importar `dart:isolate`, `dart:io` ni `package:flutter/`.
- **Separacion Presentation -> Data (`ARCH-1`):** Los archivos bajo `lib/**/presentation/` no deben importar directamente archivos bajo `/data/`.
- **Seguridad ante Desalineacion en SF2:** Slices `Uint8List.sublistView(buf, 1)` poseen `offsetInBytes` impar; el parser debe sumar `rawBytes.offsetInBytes + subDataOffset` antes de evaluar paridad de alineacion.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (`lib/**/domain/`)
- `lib/features/audio_synthesizer/domain/sf2/sf2_parser.dart`: Lectura vectorizada de muestras `smpl` sin `dart:isolate`.
- `lib/features/practice_recorder/domain/spectral_comparator_service.dart`: Igualdad estructural en `SpectralComparisonPoint` y `SpectralComparisonResult`.

### 4.2 Capa de Infraestructura / Datos (`lib/**/data/`, `lib/**/infrastructure/`)
- `lib/core/packaging/infrastructure/tunner_package_codec_service.dart`: `decodePackageAsync` via `Isolate.run`.
- `lib/features/audio_synthesizer/data/soundfont_synthesizer_service.dart`: `loadSoundFontFromBytesAsync` via `Isolate.run`.
- `lib/features/media_vault/data/timeline_mixdown_isolate_helper.dart`: Mixdown WAV y recorte temporal en `Isolate.run`.

### 4.3 Capa de Presentacion (`lib/**/presentation/`)
- `lib/features/pedagogy_report/presentation/pedagogical_report_pdf_isolate_helper.dart` y `pedagogical_report_modal.dart`: Offload de PDF y `context.select`.
- `lib/features/score_editor/presentation/score_editor_controller.dart`: `exportActiveScoreToPdfAsync` y `exportPedagogicalReportPdfAsync`.
- `lib/features/tuner/presentation/tuner_viewmodel.dart`: `importProjectFromTunnerBytesAsync` y `exportPedagogicalReportPdfAsync`.
- `lib/features/practice_recorder/presentation/spectral_comparator_modal.dart` y `spectral_comparator_painter.dart`: Cache memoizada por par de tomas, `Isolate.run` fuera de `build()` y `shouldRepaint` real.
- `lib/features/media_vault/presentation/media_vault_viewmodel.dart`: Cache de mixdown por firma de timeline y slicing asincrono en `Isolate.run`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia de Event Loop Principal:** $< 16\text{ ms}$ en ticks concurrentes durante `decodePackageAsync`, `loadSoundFontFromBytesAsync`, generacion PDF, comparacion espectral y mixdown de timeline.
- **Parseo SF2:** $< 16\text{ ms}$ en banco SF2 mediano con `Int16List.view`.
- **Rebuilds / Recalculos en Reproduccion:** $0$ invocaciones a `compareTakes` al avanzar el playhead en `SpectralComparatorModal`; $0$ resintesis de mixdown al hacer `play`/`seek` sin cambios de clips en `MediaVaultViewModel`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [ ] `test/core/performance/a2_us_1_7_heavy_compute_isolate_offload_test.dart`
- [ ] `test/core/architecture/` (limites Clean Architecture y modo strict)
- [ ] `test/features/pedagogy_report/`, `test/features/practice_recorder/`, `test/features/media_vault/`, `test/features/audio_synthesizer/`
- [ ] `flutter analyze --no-pub` sin hallazgos y `dart format --output=none --set-exit-if-changed` limpio.

---

## 7. Referencias Tecnicas y Bibliografia

1. *SoundFont Technical Specification 2.04 (RIFF/sfbk `smpl` PCM 16-bit little-endian).*
2. *Dart 3 `dart:isolate` (`Isolate.run`) & `dart:typed_data` (`Int16List.view`) Documentation.*
3. *DOC-AUDIT-2026-002: Hallazgos `UI-07`, `UI-11`, `SEC-06`, `SYN-27`, `SYN-36`.*
