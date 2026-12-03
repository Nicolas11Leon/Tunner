# Architecture Decision Record (ADR): 0265

- **ID del ADR:** `ADR-0265`
- **Título:** `Eliminación de Truncamiento por MaxAnalysisFrames, Adición de Filtro FIR Pre-decimado y Propagación de a4Ref`
- **Estado:** `Approved`
- **Fecha:** `2026-12-03`
- **Fase:** `Fase 2`

---

## 1. Contexto y Problema
El sistema de transcripción aplicaba un límite de `maxAnalysisFrames` que escalaba el salto de análisis en archivos largos, omitiendo ~75% de la señal en canciones de 3 minutos. Adicionalmente, el diezmado por promedio simple causaba aliasing y `a4Ref` no se propagaba en la interfaz MCP de transcripción.

---

## 2. Decisión Arquitectónica
1. Se elimina el escalado dinámico del salto por `maxAnalysisFrames`, manteniendo un salto fijo constante para analizar el 100% de la señal de audio.
2. Se incorpora un filtro FIR pasa-bajos simétrico de 5 taps antes de decimar ventanas para evitar aliasing.
3. Se propaga el parámetro `a4Ref` desde las herramientas MCP y el pipeline unificado hasta las entidades de notas.
4. Se refuerza el parser WAV para validar padding RIFF impar y lanzar excepciones explícitas si falta el chunk `data`.

---

## 3. Consecuencias
- **Positivas:** Cobertura analítica del 100% en archivos largos, precisión espectral mejorada con FIR, calibración de afinación configurable y robustez en parsing binario.
- **Negativas:** Mayor tiempo de procesamiento proporcional a la duración real del archivo de audio (mitigado mediante ejecución en bloques / Isolates).
