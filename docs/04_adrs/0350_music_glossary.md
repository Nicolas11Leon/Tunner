# ADR-0350: Glosario local
- Estado: Propuesto
- Fecha: 2026-12-15
## Contexto
Los términos pedagógicos requieren definiciones y ejemplos accesibles durante la práctica.
## Decisión
Mantener un catálogo de dominio local y reproducir secuencias cortas mediante el sintetizador del ViewModel.
## Consecuencias
La consulta funciona sin red. Los ejemplos son síntesis de referencia y no grabaciones instrumentales.

El render usa PCM mono y el códec WAV canónico. Los eventos describen alturas MIDI, inicio y duración; el ejecutor de cómputo evita bloquear la interfaz.
