# ADR 0226: Arquitectura Unificada para 6 Nuevos Estudios Simulables (10 Estudios Totales)

- **Estado:** Aceptado
- **Fecha:** 2026-12-03
- **Autores:** Tunner Core Engineering
- **Relacionado con:** `UC-112`, `UC-110`, `ADR 0224`

---

## 1. Contexto

Para superar la variedad de Touch Instruments de GarageBand sin duplicar codigo entre 6 nuevos motores casi identicos, se requiere una abstraccion parametrica por perfil timbrico y articulacion.

---

## 2. Decision

1. **Motor Parametrico Unificado (`EnsembleInstrumentStudioEngine`):**
   Define los 6 nuevos instrumentos (`SimulableStudioInstrument`: `strings`, `brass`, `woodwinds`, `synthPad`, `worldPlucked`, `latinPercussion`) mediante una tabla declarativa de perfiles acusticos (ataque, decaimiento, pesos armonicos, vibrato, clave/pentagrama y articulaciones) compartiendo un unico sintetizador aditivo/modal y generador de `MeasureEntity`.
2. **Hub Unificado de 10 Estudios (`GarageBandMultiInstrumentHubWidget`):**
   Expone Guitarra, Piano, Bajo, Bateria + los 6 estudios nuevos en una interfaz con pestanas/selector unificado.
3. **Modulo MCP (`EnsembleStudiosMcpModule`):**
   Registrado en `TunnerMcpBootstrap` (`expectedModuleCount = 23`).

---

## 3. Consecuencias

- **Positivas:** Cero duplicacion de codigo entre los 6 nuevos instrumentos, ampliacion inmediata de 4 a 10 estudios interactivos simulables (superando a GarageBand) y 100% cobertura en pruebas.
- **Negativas / Trade-offs:** Sintesis aditiva/modal liviana en Pure Dart (orientada a baja latencia offline), extensible en el futuro con SoundFont SF2 por instrumento.
