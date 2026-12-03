# Architecture Decision Record (ADR-0256): Validación Estricta sin Fallbacks Silenciosos en Herramientas MCP

- **ID del ADR:** `ADR-0256`
- **Título Oficial:** Adopción de Validación Estricta por Defecto y Rechazo Explícito de Fallbacks Silenciosos (`MCP-05`, `TH-49`, `TH-17`)
- **Estado:** `Aprobado`
- **Fecha de Creación:** 2026-12-03
- **Fase Asociada:** Fase 2 / Auditoría P6
- **Autor / Revisor Principal:** Equipo de Arquitectura Tunner / Lead DSP & MCP Architect

---

## 1. Contexto y Declaración del Problema
Previamente, ciertos parsers y herramientas de composición MCP aplicaban comportamientos tolerantes o fallbacks silenciosos (mapeando cadenas inválidas como `"XYZ"` a `C4`, `"C9"` a `C8`, alteraciones no estándar como `"Fx4"` a `F4`, truncando duraciones de notas, recortando desbordes de compás o clampando BPMs erróneos como `999` a `300`). En contextos de IA y asistentes automatizados (MCP), dichos fallbacks ocultan errores de especificación y generan partituras corrompidas o no intencionales.

---

## 2. Decisión Arquitectónica
Se establece la **validación estricta por defecto** en todas las interfaces de comandos y herramientas MCP de notación:
1. Rechazo inmediato ante pitches inválidos o fuera de rango (`A0`–`C8`, MIDI 21..108).
2. Rechazo explícito de BPMs fuera de rango (`999` no se clamptea, se rechaza).
3. Rechazo de desbordes de compás y duraciones inválidas en lugar de recorte silencioso.
4. Respuesta estructurada de error con `isError: true` y descripciones claras.

---

## 3. Consecuencias
- **Positivas:** Mayor robustez, precisión pedagógica y musical, detección temprana de errores por parte del LLM cliente.
- **Negativas / Mitigación:** Los clientes deben enviar datos rigurosamente válidos conforme a los esquemas; los tests que esperaban tolerancia deben usar métodos explícitos no estrictos si corresponde.
