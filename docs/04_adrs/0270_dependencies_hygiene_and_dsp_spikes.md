# ADR 0270: Auditoría de Dependencias, Higiene del Repositorio y Spikes DSP

- **ID del ADR:** `ADR-0270`
- **Título:** Estrategia de Higiene del Repositorio, Diferimiento de Actualizaciones Mayores y Benchmarks de Rendimiento DSP
- **Estado:** Aprobado
- **Fecha:** 2026-12-03

---

## 1. Contexto y Problema
El proyecto requiere asegurar la limpieza absoluta del repositorio (un único `AGENTS.md` canónico, ausencia de artefactos temporales fuera de `build/`), auditar el estado de obsolescencia de paquetes (`DEP-01`), y validar empíricamente el rendimiento de los motores DSP y OMR (`DOC-07`).

---

## 2. Decisión Arquitectónica
1. **Higiene:** Mantener un único `AGENTS.md` en la raíz y prohibir directorios residuales como `TUNER/lib`.
2. **Dependencias:** Diferenciar actualizaciones menores seguras de actualizaciones mayores disruptivas (`record 7`, `xml 7`), documentando explícitamente el diferimiento para evitar regresiones en la captura nativa de audio y parseo MusicXML.
3. **Spikes DSP:** Registrar formalmente los benchmarks basados en `Stopwatch` en `docs/spikes/` (`006` a `009`), prohibiendo cualquier invención de cifras.

---

## 3. Consecuencias
- **Positivas:** Trazabilidad completa, rendimiento de audio verificado experimentalmente bajo el umbral de 10 ms, repositorio libre de archivos huérfanos.
- **Negativas:** Ninguna.
