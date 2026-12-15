# UC-853: Historial temporal de afinación
- Actor: músico
- Fase: Fase 1
- Estado: Review

## Diagrama de caso de uso
```mermaid
flowchart LR
  M[Músico] --> H((Consultar historial))
  M --> V((Ajustar ventana))
  M --> L((Limpiar historial))
```

## Secuencia
```mermaid
sequenceDiagram
  actor M as Músico
  participant V as Vista
  participant H as Historial
  M->>V: Activa escucha
  V->>H: Registra nota, cents y tiempo
  H-->>V: Muestras visibles
  V-->>M: Traza temporal
```

## Precondiciones
Afinador disponible.

## Flujo principal
1. El músico activa la escucha y consulta la gráfica.
2. Ajusta la ventana temporal para inspeccionar el contorno.

## Flujos alternativos y de error
Sin señal se interrumpe el trazo. Al detener la escucha se congela la gráfica. Limpiar elimina las muestras.

## Postcondiciones
La gráfica refleja las muestras de la ventana seleccionada.
