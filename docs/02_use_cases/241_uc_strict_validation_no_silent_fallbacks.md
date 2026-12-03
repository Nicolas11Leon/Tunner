# Caso de Uso (UC-241): Validación Estricta sin Fallbacks Silenciosos en Herramientas MCP de Notación y Composición

- **ID del Caso de Uso:** `UC-241`
- **Título:** Validación Estricta sin Fallbacks Silenciosos (`MCP-05`, `TH-49`, `TH-17`)
- **Fase Asociada:** Fase 2 / Auditoría P6

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    Client["Cliente MCP / LLM"] -->|Invoca Herramienta de Notación / Composición| Module["NotationEditorMcpModule / Facade"]
    Module -->|Valida Pitch, Duración, Compás, BPM| Validator{¿Datos Válidos?}
    Validator -->|No (Ej. 'XYZ', 'C9', 999 BPM)| Error["Retorna McpToolResult.error con isError: true y motivo claro"]
    Validator -->|Sí| Execution["Ejecuta Operación Correctamente"]
    Execution -->|Resultado con éxito| Client
```

---

## 2. Flujo Principal y Alternativos

1. **Flujo Principal (Validación Exitosa):** El cliente invoca herramientas de composición o edición de partituras proporcionando notas con alturas válidas dentro del rango `A0`–`C8` (MIDI 21..108), duraciones válidas sin truncamientos silenciosos, compases ajustados sin desbordes y BPM válido (ej. dentro de rango razonable, rechazando `999` en lugar de clampear a `300`). El sistema procesa la solicitud con éxito.
2. **Flujo Alternativo de Error (Pitch inválido o fuera de rango):** Si el cliente envía alturas como `"XYZ"`, `"C9"` (por encima de `C8`) o alteraciones inválidas como `"Fx4"`, el módulo detecta el fallo y rechaza estrictamente la solicitud retornando un error explícito (sin fallback silencioso a `C4`, `C8` o `F4`).
3. **Flujo Alternativo de Error (BPM o Parámetros fuera de rango):** Si se envía un BPM excesivo o inválido (ej. `999`), el sistema rechaza la solicitud en lugar de clampurla silenciosamente a `300`.
4. **Flujo Alternativo de Error (Desbordes o duraciones truncadas):** Si las notas exceden los límites del compás o sufren recortes silenciosos, el sistema rechaza la operación informando el desborde exacto.

---

## 3. Precondiciones y Postcondiciones
- **Precondiciones:** El servidor MCP se encuentra inicializado y operando en modo estricto por defecto.
- **Postcondiciones:** Ningún dato inválido altera silenciosamente el estado de la partitura o modelo de notas.
