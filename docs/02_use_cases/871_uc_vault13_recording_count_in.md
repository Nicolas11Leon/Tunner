# UC-871 — Contar antes de grabar

## Actor y objetivo
El músico se prepara con un metrónomo antes de interpretar una toma.

## Casos de uso
~~~mermaid
flowchart LR
  U[Músico] --> C((Configurar conteo))
  U --> G((Grabar toma))
  G --> P((Reproducir conteo))
  U --> X((Cancelar conteo))
~~~

## Secuencia
~~~mermaid
sequenceDiagram
  actor U as Músico
  participant V as Bóveda
  participant S as Servicio de retorno
  U->>V: Grabar
  V->>V: Preparar prefijo
  V->>S: Reproducir conteo y base, capturar
  V->>V: Avanzar cabezal al terminar conteo
  U->>V: Guardar
  V->>S: Detener y retirar prefijo
  S-->>V: Toma compensada
~~~

## Precondiciones
Hay una base audible y una ruta calibrada.

## Flujo principal
1. Seleccionar uno o dos compases.
2. Iniciar la toma y escuchar el conteo.
3. Guardar la interpretación alineada con el cabezal inicial.

## Alternativas y errores
- Sin conteo se inicia directamente.
- Detener durante el conteo cancela la toma.
- Si falla la captura o cambia la ruta, informar el error.

## Postcondiciones
La toma guardada excluye el conteo y se coloca en la posición inicial.
