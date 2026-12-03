# Documento Técnico: Validación Estricta sin Fallbacks Silenciosos (Historia #362)

- **ID del Documento:** `DOC-MCP-2026-362`
- **Título Oficial:** Especificación Técnica de Validación Estricta y Rechazo Explícito de Anomalías en Notación MCP (`MCP-05`, `TH-49`, `TH-17`)
- **Estado:** `Approved`
- **Fecha de Creación:** 2026-12-03
- **Fase Asociada:** Fase 2 / Auditoría P6

---

## 1. Resumen Ejecutivo
Este documento especifica la implementación de validación estricta por defecto en todas las herramientas MCP de notación y composición (`NotationEditorMcpModule`, `TunnerHeadlessFacade`, `SpelledPitch`, etc.), eliminando cualquier fallback silencioso (como `"XYZ"` -> `C4`, `"C9"` -> `C8`, `"Fx4"` -> `F4`, truncamientos de duración, recortes de desborde de compás y clamping silencioso de BPM `999` -> `300`). En su lugar, se devuelve un error estructurado `McpToolResult.error` con `isError: true` y un mensaje detallado.

---

## 2. Especificación Técnica y Arquitectura

- **REQ-VAL-01 (Pitch Estricto):** Parsing de notas musicales exige notación válida (letra A-G, alteraciones opcionales `#`, `b`, natural y octava numérica de 0 a 8 respetando rango absoluto `A0` a `C8`, MIDI 21..108). Cadenas malformadas como `"XYZ"`, `"C9"` o `"Fx4"` deben generar un error explícito en `SpelledPitch.parseStrict` o validación de módulo MCP.
- **REQ-VAL-02 (BPM Estricto):** Valores de BPM fuera de rango válido (ej. `<= 0` o `> 300`, como `999`) son rechazados explícitamente en lugar de aplicar clamping silencioso.
- **REQ-VAL-03 (Duraciones y Desbordes):** Notas cuya duración exceda los límites del compás o requieran truncamiento silencioso deben ser rechazadas con un error descriptivo de desborde de ticks.
- **REQ-VAL-04 (Manejo de Errores MCP):** Todas las fallas de validación responden con `McpToolResult.error(...)` con `isError: true`.
