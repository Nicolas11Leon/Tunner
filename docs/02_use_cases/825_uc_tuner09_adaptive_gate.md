# UC 825: adaptar el umbral al ruido ambiental

Actor: músico. Precondición: captura activa y perfil de micrófono disponible.
Postcondición: se publican tonos aceptados con el umbral adaptado.

```mermaid
flowchart LR
  M[Músico] --> U((Afinar instrumento))
  U --> G((Adaptar compuerta))
```

```mermaid
sequenceDiagram
  participant C as Captura
  participant P as Pipeline
  participant G as Compuerta
  C->>P: PCM
  P->>G: RMS, tono, duración
  G-->>P: Aceptar o rechazar
  P-->>C: Resultado de afinación
```

Flujo principal: se mide el fondo sin tono, se ajusta el umbral y se
aceptan notas por encima de él. Alternativas: ante silencio se reduce el piso;
ante datos inválidos se cierra la compuerta; una nueva calibración reinicia
el estado.
