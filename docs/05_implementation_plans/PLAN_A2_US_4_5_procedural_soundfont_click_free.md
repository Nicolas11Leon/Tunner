# Plan de Implementación: Banco Procedural SoundFont sin Clicks ni Aliasing (A2-US-4.5)

- **ID del Plan:** `PLAN-AUDIO-2026-A2US45`
- **Título de la Implementación:** Corrección Integral de Banco Procedural SoundFont: Bucles de N Periodos, Crossfade de Potencia Constante y PolyBLEP Antialiasing
- **Fase del Proyecto:** `Fase 2 / Fase 4`
- **Estado:** `Aprobado`
- **ADR Relacionado:** `docs/04_adrs/0236_procedural_soundfont_click_free_polyblep_and_nyquist.md`
- **Documento Técnico Base:** `docs/03_technical_specifications/DOC_A2_US_4_5_procedural_soundfont_click_free.md`

---

## 1. Alcance y Objetivos

### 1.1 Objetivo Primario
Refactorizar la generación wavetable en `TunnerAcousticSoundFontBank` para garantizar transiciones de bucle perfectamente continuas (sin clicks), eliminar el aliasing mediante PolyBLEP y control estricto de Nyquist, y asegurar un crossfade de potencia constante.

### 1.2 Límites del Alcance
- **Incluido:**
  - Modificación de `lib/features/audio_synthesizer/domain/sf2/tunner_acoustic_soundfont_bank.dart`.
  - Creación de pruebas unitarias específicas en `test/features/audio_synthesizer/a2_us_4_5_procedural_soundfont_click_free_test.dart`.
  - Redacción de documentación técnica, plan de implementación y ADR.
- **Excluido:**
  - Modificación de parsers externos de archivos SF2 binarios (fuera del banco procedural interno).

---

## 2. Plan Paso a Paso de Ejecución

### Paso 1: Escritura del Test de Regresión (TDD Red Phase)
- Crear `test/features/audio_synthesizer/a2_us_4_5_procedural_soundfont_click_free_test.dart` verificando los saltos en bucles y límites de armónicos.

### Paso 2: Refactorización del Banco Procedural (`tunner_acoustic_soundfont_bank.dart`)
- Implementar cálculo de períodos enteros exactos (`N_periods`).
- Aplicar crossfade de potencia constante con senos y cosenos en las uniones de bucle.
- Asegurar acumulación de fase lineal y protección Nyquist (`k * f0 < 0.45 * fs`).

### Paso 3: Verificación y Aseguramiento de Calidad
- Ejecución de pruebas y validación de formato canónico Dart.
