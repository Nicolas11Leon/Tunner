# Documentación Técnica: Reproducción de Partitura con Códec Canónico, Registro de Voces y Ligaduras (A2-US-3.9)

- **ID del Documento:** `DOC-SHEET-MUSIC-2026-39`
- **Título Oficial:** `Reproducción de Partitura con Códec Canónico, Registro de Voces, Ligaduras y Dinámica en ScorePlaybackCoordinator`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-02`
- **Fase Asociada:** `Fase 3`
- **Autor / Revisor Principal:** `Equipo de Ingeniería Tunner / Arquitectura Audio-DSP`

---

## 1. Resumen Ejecutivo (Executive Summary)

La historia A2-US-3.9 (Issue #339) resuelve cuatro defectos críticos en el motor de reproducción de partituras (`ScorePlaybackCoordinator`):
1. **Errores de enharmonía (Cb4 sonando como 71 y B#3 como 48):** Se elimina el mapeo rudimentario o fallido basado en strings heurísticos, delegando en el códec canónico estricto de teoría (`PitchConverter` / `SpelledPitch`) que evalúa correctamente `Cb4 -> 59` y `B#3 -> 60`.
2. **Re-articulación espuria en ligaduras (`isTied` / `NoteTie`):** Las notas ligadas con sus predecesoras en la misma voz se fusionan acústicamente, omitiendo eventos `noteOn` repetidos y prolongando el ciclo de vida sin re-atacar el sintetizador.
3. **Apagado incorrecto en unísonos polifónicos (`noteOff` cross-voice):** El registro de voces activas se indexa estrictamente por la tupla `(voice, midiPitch)` y mantiene un conteo de referencias (`referenceCount`) por `midiPitch` en el pool de síntesis, garantizando que el `noteOff` de una voz no interrumpa un unísono sostenido por otra voz independiente.
4. **Velocity fija ignorando dinámica:** Se respeta la velocidad expresiva derivada de la dinámica musical (`pp`, `p`, `mp`, `mf`, `f`, `ff`) o del objeto `ExpressiveNote` en lugar de una velocidad estática de `0.85`.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Anteriormente, `ScorePlaybackCoordinator` convertía nombres de notas a enteros MIDI utilizando heurísticas case-insensitive frágiles que fallaban en alteraciones complejas como `Cb4` o `B#3`. Además, al evaluar los sub-ticks de reproducción, trataba cada nota de forma aislada sin verificar si estaba ligada (`isTied == true`), provocando cortes audibles (re-articulaciones). Asimismo, el apagado de notas se realizaba por `midiPitch` global, por lo que si dos voces tocaban la misma nota simultáneamente y una terminaba antes, apagaba el sintetizador global para ambas voces.

### 2.2 Fundamento Teórico / Acústico
- **Conversión de Altura:** Basada en `SpelledPitch` y `PitchConverter` en `lib/core/domain/theory/theory.dart`, donde el número MIDI se calcula inequívocamente a partir del paso diatónico, alteración y octava.
- **Dinámica y Velocity:** Mapeo estándar MIDI 1.0 de dinámicas musicales:
  $$\text{pp} \to 32, \quad \text{p} \to 48, \quad \text{mp} \to 64, \quad \text{mf} \to 80, \quad \text{f} \to 96, \quad \text{ff} \to 112$$
- **Gestión de Voces e Hilos Polifónicos:** Clave compuesta `(voice, midiPitch)` para evitar colisiones de notas concurrentes en distintos pentagramas o voces polifónicas.

---

## 3. Especificación Funcional Detallada

- **REQ-01:** `ScorePlaybackCoordinator.noteNameToMidi` debe delegar exclusivamente en `PitchConverter.tryNoteNameToMidi` (ej. `Cb4 -> 59`, `B#3 -> 60`).
- **REQ-02:** Las notas con `isTied == true` que continúan una nota activa previa en la misma voz e igual altura no deben disparar un nuevo `noteOn` (se fusionan).
- **REQ-03:** El apagado (`noteOff`) de una voz debe decrementar el contador de referencias globales del sintetizador solo cuando ninguna otra voz mantenga activo ese mismo `midiPitch`.
- **REQ-04:** La velocidad (`velocity`) enviada al sintetizador debe reflejar la dinámica de la nota (`pp`..`ff`).

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (`lib/features/sheet_music/domain/score_playback_coordinator.dart`)
Se introduce el registro de voces activas:
```dart
class _ActiveVoiceKey {
  final int voice;
  final int midiPitch;
  const _ActiveVoiceKey(this.voice, this.midiPitch);
  // ... equals & hashCode
}
```
Y el seguimiento de notas ligadas y conteo de referencias en el sintetizador.

---

## 5. Pruebas y Validación (QA)

Se implementó el archivo de pruebas exhaustivas en `test/features/sheet_music/a2_us_3_9_score_playback_voices_and_ties_test.dart`, cubriendo los 5 defectos requeridos.
