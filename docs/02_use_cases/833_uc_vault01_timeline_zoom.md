# UC 833: ajustar la vista multipista

## Actor y objetivo
El editor ajusta la escala de la línea de tiempo para inspeccionar clips.

```mermaid
flowchart LR
  E[Editor] --> H((Ajustar escala horizontal))
  E --> V((Ajustar altura de pistas))
  E --> I((Inspeccionar clips))
```

## Precondiciones
La bóveda muestra una línea de tiempo abierta.

## Flujo principal
El editor cambia la escala o altura; la vista actualiza las dimensiones y conserva las posiciones temporales.

```mermaid
sequenceDiagram
  actor E as Editor
  participant V as Vista
  participant M as ViewModel
  E->>V: Ajustar zoom
  V->>M: Solicitar escala
  M->>M: Limitar valor
  M-->>V: Notificar cambio
  V-->>E: Mostrar pistas actualizadas
```

## Alternativas y errores
Al alcanzar un límite la escala permanece dentro del rango. Una forma vacía no se dibuja.

## Postcondiciones
Los clips mantienen sus tiempos y las superficies de pintura permanecen aisladas.
