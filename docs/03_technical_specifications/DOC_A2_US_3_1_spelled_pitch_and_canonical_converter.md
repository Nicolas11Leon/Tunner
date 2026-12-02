# Documentacion Tecnica: A2-US-3.1 SpelledPitch y Conversor Canonico Unico Nota-MIDI-Frecuencia

## Metadatos del Documento

- **ID del Documento:** `DOC-THEORY-2026-331`
- **Título Oficial:** Nucleo de Teoria Musical Pura: `SpelledPitch` y Conversor Canonico Unico Nota-MIDI-Frecuencia
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-02`
- **Última Modificación:** `2026-12-02`
- **Fase Asociada:** `Fase 3 (P3 - Nucleo de Teoria Musical)`
- **Autor / Revisor Principal:** `Equipo de Arquitectura Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación define el núcleo fundacional de teoría musical pura en `lib/core/domain/theory/`, introduciendo la entidad de valor inmutable `SpelledPitch` y el conversor canónico único `PitchConverter` para conversiones bidireccionales entre nombre de nota deletreada, número MIDI y frecuencia en Hz.

Con esta unificación se erradica la representación de alturas como cadenas de texto libres (`String`) y se consolidan las implementaciones duplicadas dispersas entre codecs, intérprete DSL, coordinador de reproducción, entidad del afinador, servicio de transposición, analizadores de MusicXML/MIDI, renderizadores PDF/partitura, adaptador pedagógico y terminal, garantizando determinismo acústico, soporte completo del rango MIDI (`C-1` a `G9`, `[0, 127]`), alteraciones dobles (`-2..+2`) y validación estricta sin fallbacks silenciosos hacia `C4`.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

La auditoría forense v2 (`TH-01`, `TH-03`, `TH-57`, `TH-58`, `TH-54`, `MCP-05`) evidenció que la altura musical se modelaba como `String` sin tipo en `score_tree.dart` y coexistían al menos 11 conversores independientes nombre-MIDI-frecuencia con discrepancias graves:

1. **Inconsistencia ante alteraciones dobles:** `C##4` producía `62` en el codec e intérprete DSL, `-1` en `ScorePlaybackCoordinator`, `null` en `InstrumentTranspositionService` y `0.0` Hz en `NoteEntity.frequencyForNote`.
2. **Inconsistencia en el borde de octava MIDI y rangos extremos:** El codec restringía octavas a `[0, 8]` (mapeando `C9` a `108` e impidiendo `C-1`), mientras que el intérprete DSL retornaba `120` para `C9`. Asimismo, `ScorePlaybackCoordinator.noteNameToMidi` omitía el acarreo de octava en `Cb4` (retornando `71` en lugar de `59`).
3. **Corrupción silenciosa ante entradas inválidas:** `TunnerDslInterpreter.pitchToMidi` retornaba `60` (`C4`) por defecto ante entradas inválidas como `"H4"`, y `CanonicalPitchNotationCodec.parse` aceptaba texto corrupto como `"Mi bemol 4"` mapeándolo silenciosamente a `E4` mediante búsqueda de enteros embebidos.
4. **Ausencia de soporte formal para notación alemana:** No existía un parser dedicado que distinguiera `H` (Si natural) y `B` (Si bemol) junto con los sufijos cromáticos alemanes (`-is`, `-isis`, `-es`, `-eses`).

### 2.2 Fundamento Teórico / Físico / Musical

El modelo matemático implementado cumple los estándares MIDI 1.0, Scientific Pitch Notation (SPN), solfeo latino, notación alemana y afinación temperada 12-EDO modulada por tabla de temperamento en cents:

1. **Número MIDI desde altura deletreada (`SpelledPitch`):**
   Sean $\text{step} \in \{\text{C}, \text{D}, \text{E}, \text{F}, \text{G}, \text{A}, \text{B}\}$ con semitono natural $s(\text{step}) \in \{0, 2, 4, 5, 7, 9, 11\}$, alteración $a \in [-2, +2] \subset \mathbb{Z}$ y octava científica $o \in [-1, 9] \subset \mathbb{Z}$:
   $$\text{midi} = (o + 1) \cdot 12 + s(\text{step}) + a$$
   Sujeto a la restricción canónica MIDI 1.0:
   $$0 \le \text{midi} \le 127 \quad (\text{desde } \text{C}_{-1} = 0 \text{ hasta } \text{G}_9 = 127)$$

2. **Frecuencia en Hz desde número MIDI (12-EDO):**
   Dada una referencia de concierto $f_{\text{A4}} > 0$ (por defecto $440.0\text{ Hz}$):
   $$f(\text{midi}) = f_{\text{A4}} \cdot 2^{\frac{\text{midi} - 69}{12}}$$
   En el rango MIDI completo $[0, 127]$ con $f_{\text{A4}} = 440.0\text{ Hz}$, esto cubre desde $\text{C}_{-1} \approx 8.1758\text{ Hz}$ hasta $\text{G}_9 \approx 12543.854\text{ Hz}$, abarcando todo el espectro vocal humano (~60 Hz a ~1500 Hz) e instrumental orquestal/contemporáneo ($A_0 = 27.5\text{ Hz}$ a $C_8 = 4186.01\text{ Hz}$).

3. **Modulación por temperamento histórico o microtonal:**
   Dado un desplazamiento $\Delta_{\text{cents}}(d)$ para el grado cromático relativo $d = ((\text{midi} \bmod 12) - (\text{rootKey} \bmod 12) + 12) \bmod 12$, con anclaje opcional en $\text{A4}$ ($\Delta_{\text{eff}} = \Delta_{\text{cents}}(d) - \Delta_{\text{cents}}(d_{\text{A4}})$):
   $$f_{\text{temp}}(\text{midi}) = f_{\text{A4}} \cdot 2^{\frac{\text{midi} - 69}{12}} \cdot 2^{\frac{\Delta_{\text{eff}}}{1200}}$$

4. **Conversión inversa frecuencia a MIDI continuo y desviación en cents:**
   $$\text{midi}_{\text{cont}}(f) = 69 + 12 \cdot \log_2\left(\frac{f}{f_{\text{A4}}}\right) = 69 + 12 \cdot \frac{\ln(f / f_{\text{A4}})}{\ln 2}$$
   $$\text{midi}_{\text{round}} = \operatorname{round}(\text{midi}_{\text{cont}}(f))$$
   $$\text{cents} = 1200 \cdot \log_2\left(\frac{f}{f_{\text{ref}}}\right) = (\text{midi}_{\text{cont}}(f) - \text{midi}_{\text{round}}) \cdot 100$$

5. **Invariantes de deletreo diatónico y paso en pentagrama:**
   El índice diatónico natural $i(\text{step}) \in \{0..6\}$ ($\text{C}=0, \dots, \text{B}=6$) determina el paso diatónico absoluto sobre el pentagrama:
   $$\text{diatonicStep} = o \cdot 7 + i(\text{step})$$
   Y para transposición/deletreo diatónico relativo a una tónica de índice $i_0$ y grado $g$:
   $$\text{letter} = (i_0 + g) \bmod 7, \qquad \text{alter} = \text{semitones} - s(\text{letter})$$

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** `SpelledPitch(step, alter, octave)` debe validar estrictamente `alter in [-2, 2]`, `octave in [-1, 9]` y `midi in [0, 127]`, lanzando `RangeError` ante cualquier violación.
- **REQ-02:** `SpelledPitch.midi` debe calcular `(octave + 1) * 12 + step.naturalSemitone + alter` preservando el acarreo de octava en enarmonías de borde (`Cb4 == 59`, `B#3 == 60`).
- **REQ-03:** `SpelledPitch.frequency({double a4 = 440.0, PitchTemperament temperament = PitchTemperament.equal, int rootKey = 0, bool anchorA4 = false})` debe calcular la frecuencia exacta en Hz validando que `a4 > 0` y `a4.isFinite`.
- **REQ-04:** `SpelledPitch.parse` debe soportar SPN (`C#4`, `Bb3`, `C##4`, `Fx4`, `Cb4`, `C-1`, `G9`, `B4`, `b4`), solfeo latino (`Do4`, `Do#4`, `Reb3`, `Si4`, `Dob4`, `Sol#5`, unicode `♯`/`♭`/`𝄪`/`𝄫`) y notación alemana (`H`, `H4`, `B`, `Fis4`, `Es3`, `As4`, `Ces4`, `Dis4`, `Cisis4`, `Heses4`).
- **REQ-05:** Ante cualquier entrada inválida, vacía, truncada, con alteración mayor a doble (`C###4`), octava fuera de rango (`C10`, `C-2`), MIDI fuera de rango (`G#9`, `Cb-1`), o texto no musical (`"Mi bemol 4"`, `"XYZ"`), `SpelledPitch.parse` y `PitchConverter.noteNameToMidi` deben lanzar `InvalidPitchFormatException` (subclase de `FormatException`) y nunca retornar `C4` por defecto.
- **REQ-06:** Todos los conversores nota-MIDI-frecuencia duplicados en `lib/` deben delegar en `PitchConverter` y `SpelledPitch` manteniendo intacta la separación arquitectónica de capas limpias.

### 3.2 Casos de Borde y Condiciones de Error

- **Límites MIDI exactos:** `C-1` (`midi = 0`, `~8.18 Hz`) y `G9` (`midi = 127`, `~12543.85 Hz`) deben ser aceptados; `Cb-1` (`midi = -1`) y `G#9` (`midi = 128`) deben lanzar excepción.
- **Ambigüedad `B` entre SPN y Alemán:** En modo `PitchNotation.auto`, `'B4'`/`'B'` se interpreta como SPN (`B` natural, MIDI 71) para preservar compatibilidad con todo el corpus inglés/latino, mientras `'H'`/`'H4'` y formas inequívocas con `-is`/`-es` (`Fis4`, `Es3`, `Ces4`, `As4`) se resuelven como alemán. Con `PitchNotation.german`, `'B'`/`'B4'` se resuelve explícitamente como `Bb` (`alter = -1`, MIDI 70).
- **Silencios y marcadores nulos:** Marcadores como `'--'`, `'rest'` o `'silencio'` lanzan `InvalidPitchFormatException` en `parse(...)` y retornan `null` en `tryParse(...)`.
- **Entradas numéricas inválidas en Hz:** `frequencyHz <= 0`, `NaN` o `Infinity` lanzan `ArgumentError` en `PitchConverter.frequencyToMidi` y `frequencyToContinuousMidi`.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Ubicación: `lib/core/domain/theory/` (Pure Dart, cero dependencias de Flutter, UI, `dart:io`, `dart:isolate` ni `features/`):

- `pitch_step.dart`: Enum `PitchStep` (`c..b`), `PitchNotation` (`auto`, `spn`, `solfege`, `german`) y excepción `InvalidPitchFormatException`.
- `pitch_temperament.dart`: Entidad pura `PitchTemperament` (tabla de 12 offsets en cents) para desacoplar la teoría central de `features/tuner/`.
- `spelled_pitch.dart`: Value object inmutable `SpelledPitch` con validación estricta, getters (`midi`, `pitchClass`, `diatonicStep`, `accidentalSymbol`, `spn`, `solfege`), formateadores (`toSpn()`, `toSolfege()`, `toGerman()`), cálculo de frecuencia, parsers y constructores `fromParts` / `fromMidi` / `fromFrequency`.
- `pitch_converter.dart`: Fachada estática canónica `PitchConverter` para toda conversión `String <-> SpelledPitch <-> int midi <-> double frequencyHz <-> cents`.
- `theory.dart`: Archivo barril de exportación pública del núcleo de teoría.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Los parsers de formatos externos (`musicxml_score_parser.dart`, `midi_score_parser.dart`) y servicios de audio (`soundfont_synthesizer_service.dart`) consumen directamente `PitchConverter` y `SpelledPitch` sin reimplementar tablas de semitonos ni fórmulas exponenciales o logarítmicas.

### 4.3 Capa de Presentación (Presentation Layer)

Los renderizadores (`real_sheet_music_painter.dart`) y ViewModels (`tuner_viewmodel.dart`, `chord_analyzer_modal.dart`, `production_acoustic_lab_workspace_view.dart`) consumen el núcleo canónico para pasos diatónicos y frecuencias de referencia.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Complejidad Temporal:** $O(1)$ en todas las operaciones aritméticas (`midi`, `frequency`, `frequencyToContinuousMidi`, `midiToSpn`, `midiToSolfege`).
- **Asignación de Memoria:** Cero asignaciones dinámicas innecesarias en rutas de audio en tiempo real (`PitchConverter.midiToFrequency`, `PitchConverter.frequencyToContinuousMidi`, `PitchConverter.centsBetween`).
- **Pureza Arquitectónica:** Validado mediante `test/core/architecture/arch_1_clean_architecture_boundaries_test.dart` y grafo de importación (`import_graph_architecture_test.dart`).

---

## 6. Plan de Pruebas y Validación (QA)

- [ ] Pruebas de reproducción de defectos y cobertura unitaria en `test/core/domain/theory/a2_us_3_1_spelled_pitch_test.dart`.
- [ ] Regresión completa de suites afectadas (DSL, codec, MIDI/MusicXML, painter, PDF, `NoteEntity`, `TemperamentEngine`, `ScorePlaybackCoordinator`, `InstrumentTranspositionService`, `InstrumentPedagogyAdapterEngine`, `StemAudioSynthesizer`, `PolyphonicVoicePool`, arquitectura).
- [ ] Análisis estático con `flutter analyze --no-pub` en 0 issues.
- [ ] Formateo exclusivo de archivos creados o modificados con `dart format`.

---

## 7. Referencias Técnicas y Bibliografía

1. *MIDI 1.0 Detailed Specification - Note Numbers (0..127) and Tuning Standard.*
2. *Acoustical Society of America (ASA) / ANSI S1.1 - Scientific Pitch Notation.*
3. *Riemann Musiklexikon - Deutsche Tonbezeichnungen (H/B, -is/-es).*
4. *Standard Music Font Layout (SMuFL) - W3C Music Notation Community Group.*
