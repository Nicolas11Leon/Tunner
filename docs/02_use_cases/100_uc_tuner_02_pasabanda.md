# UC-100: Aislamiento de tesitura del instrumento

## Actores y caso de uso
```mermaid
flowchart LR
  A[Músico] --> B((Afinar instrumento con aislamiento))
  B --> C[Sistema de captura]
```

## Precondiciones
Captura activa y tesitura válida seleccionada.

## Flujo principal
1. El músico selecciona un instrumento con aislamiento activo.
2. El sistema configura la banda y filtra cada bloque de audio.
3. El detector estima el tono de la señal filtrada.

## Flujo alternativo y error
En modo universal o con límites inválidos se omite el filtro. Un cambio de frecuencia de muestreo reinicia sus estados.

## Postcondiciones
La estimación se comunica por el canal existente; no se almacena audio.

```mermaid
sequenceDiagram
  actor M as Músico
  participant P as Pipeline
  participant D as Detector
  M->>P: Seleccionar tesitura
  P->>P: Configurar cortes y filtrar PCM
  P->>D: Analizar señal acondicionada
  D-->>M: Tono estimado
```
