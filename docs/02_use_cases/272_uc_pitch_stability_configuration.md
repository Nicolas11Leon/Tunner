# UC-272: Configurar estabilidad de lectura tonal

**Actor:** Músico. **Precondiciones:** ajustes de micrófono disponibles. **Postcondiciones:** valor validado, aplicado al worker y guardado localmente.

```mermaid
flowchart LR
    U[Músico] --> A((Ajustar estabilidad tonal))
    A --> P[(Preferencias locales)]
    A --> D[Worker de audio]
```

## Flujo principal

1. El músico abre parámetros avanzados del micrófono.
2. Selecciona respuesta directa, moderada, estable o un tiempo personalizado.
3. El sistema valida 0–500 ms, aplica la configuración y la guarda localmente.
4. MPM entrega tonos confirmados; el filtro suaviza en log-frecuencia según el ajuste.

```mermaid
sequenceDiagram
    actor U as Músico
    participant UI as Ajustes avanzados
    participant P as Preferencias locales
    participant W as Worker MPM
    U->>UI: Elegir tiempo de estabilidad
    UI->>W: Aplicar configuración validada
    UI->>P: Guardar sin conexión
    W-->>UI: Tonos confirmados y suavizados
```

## Alternativas y errores

- Preferencia ausente o inválida: usar 0 ms.
- Sin tono o lock: limpiar el estado para evitar lectura antigua.
- Salto grande o cambio de configuración: reiniciar el suavizado con la lectura vigente.
- Silencio y señal ruidosa siguen las reglas de rechazo de MPM y Tone Lock existentes; no se garantiza ±0,2 cents para ellas.
