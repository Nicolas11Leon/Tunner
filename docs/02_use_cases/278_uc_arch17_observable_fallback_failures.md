# UC-278: detectar fallos y conservar fallbacks observables

**Actor:** Músico que importa audio, carga una pista o usa el estudio offline. **Precondiciones:** el servicio opera con dependencias locales o gateways inyectados. **Postcondiciones:** el fallback conserva el comportamiento acordado y el logger registra la causa de los errores de operación.

## Diagrama de casos de uso

```mermaid
flowchart LR
    U[Músico] --> I((Importar audio))
    U --> P((Guardar ajustes))
    U --> D((Cargar pista DJ))
    I --> W[Worker de transcripción]
    P --> G[Proveedor local de directorio]
    D --> A[Grafo nativo de audio]
    W --> L[Logger con contexto]
    G --> L
    A --> L
    L --> F[Fallback offline conservado]
```

## Precondiciones y postcondiciones

- **Precondiciones:** el servicio tiene configurado su logger y recibe una operación normal.
- **Postcondiciones:** los fallos absorbidos para fallback registran contexto y stack trace; limpieza secundaria y sondeos de plataforma mantienen su semántica documentada.

## Flujo principal

1. El servicio intenta la operación prioritaria: transcripción aislada, directorio de documentos o grafo nativo.
2. La operación falla.
3. El servicio registra componente, operación, excepción y stack trace.
4. El servicio mantiene el fallback offline definido para ese componente.
5. El usuario recibe el resultado/fallback ya existente.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    actor U as Músico
    participant S as Servicio local
    participant O as Operación prioritaria
    participant L as IStudioLogger
    participant F as Fallback offline
    U->>S: Importar, guardar o cargar audio
    S->>O: Ejecutar operación prioritaria
    O--xS: Excepción con stack trace
    S->>L: warning/error con contexto y causa
    S->>F: Continuar con fallback existente
    F-->>S: Resultado de respaldo
    S-->>U: Resultado/fallback actual
```

## Flujos alternativos y errores

- **No hay logger configurado en DJ:** se usa `NoOpStudioLogger` para conservar compatibilidad; los composition roots pueden inyectar el logger productivo.
- **El fallback también falla:** el error de fallback sigue la política del contrato y no se reemplaza por el error original.
- **Limpieza secundaria falla:** se conserva el error principal y se mantiene el archivo temporal/backup para recuperación.
- **Sondeo de capacidad FFI falla:** el estado de disponibilidad o los dispositivos predeterminados señalan la capacidad disponible.
