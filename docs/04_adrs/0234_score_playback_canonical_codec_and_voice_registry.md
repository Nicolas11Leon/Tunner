# ADR 0234: Score Playback Canonical Codec and Voice Registry

- **Estado:** `Aprobado`
- **Fecha:** `2026-12-02`
- **Contexto:** El sistema de reproducción de partituras (`ScorePlaybackCoordinator`) presentaba discrepancias en el cálculo MIDI para alteraciones complejas (`Cb4`, `B#3`), re-articulaciones indeseadas en notas ligadas (`isTied`), interrupciones erróneas de unísonos en voces independientes y uso de velocidad constante.
- **Decisión:** 
  1. Delegar toda conversión de altura exclusivamente en `PitchConverter`.
  2. Implementar un registro de voces activas indexado por la tupla compuesta `(voice, midiPitch)` junto con un contador de referencias globales por `midiPitch` para el pool de síntesis.
  3. Fusionar notas ligadas consecutivas de la misma voz para omitir ataques redundantes (`noteOn`).
  4. Mapear dinámicas musicales (`pp`..`ff`) a la velocidad MIDI correspondiente.
- **Consecuencias:** Reproducción acústica polifónica precisa, determinista y conforme a los estándares teóricos del proyecto.
