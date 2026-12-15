# UC-858: Guardar estadísticas de afinación

## Actor
Músico.

## Diagrama de casos de uso
```mermaid
flowchart LR
  M[Músico] --> C[Capturar afinación]
  C --> G[Guardar resumen]
```

## Secuencia
```mermaid
sequenceDiagram
  actor M as Músico
  participant A as Afinador
  participant S as Historial
  M->>A: Inicia captura
  A->>A: Acumula observaciones
  M->>A: Detiene captura
  A->>S: Guarda resumen por instrumento
```

## Precondiciones
La captura está disponible y el instrumento está seleccionado.

## Flujo principal
1. Iniciar captura.
2. Acumular desviación y aciertos por instrumento.
3. Detener captura y guardar el resumen.

## Alternativas y errores
Sin observaciones no se crea una sesión. Si falla la escritura se informa
del error y se conserva el historial previo.

## Postcondiciones
El historial local contiene como máximo 200 sesiones.
