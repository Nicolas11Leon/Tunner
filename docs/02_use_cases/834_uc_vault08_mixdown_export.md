# UC 834: exportar mezcla multipista

## Actor y objetivo
El editor exporta la mezcla de una sesión.

```mermaid
flowchart LR
  E[Editor] --> X((Exportar mezcla))
  X --> F((Elegir formato))
  X --> P((Consultar progreso))
```

## Precondiciones
La sesión contiene clips y hay un destino disponible.

## Flujo principal
El editor elige formato; el sistema mezcla, codifica y entrega el archivo.

```mermaid
sequenceDiagram
  actor E as Editor
  participant V as Vista
  participant W as Worker
  E->>V: Exportar
  V->>W: Mezclar y codificar
  W-->>V: Avance
  W-->>V: Archivo
  V-->>E: Confirmar guardado
```

## Alternativas y errores
Una sesión vacía o un codificador ausente produce un error visible.

## Postcondiciones
El archivo válido queda guardado o se informa el fallo.
