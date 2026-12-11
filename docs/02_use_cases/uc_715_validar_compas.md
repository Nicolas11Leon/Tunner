# UC-715: Validar y completar un compás

## Precondiciones
Hay una partitura con al menos un compás abierto en el editor.

## Diagrama de casos de uso
```mermaid
flowchart LR
  U[Usuario] --> V((Consultar diagnóstico rítmico))
  U --> C((Completar con silencios))
  U --> D((Deshacer edición))
```

## Flujo principal
1. El usuario selecciona un compás y consulta su diagnóstico automático.
2. Si hay huecos, solicita completarlos.
3. El editor inserta silencios en cada hueco y actualiza el diagnóstico.

## Flujos alternativos y errores
- Si hay eventos fuera de límites o con duración no positiva, la reparación se deshabilita y se informa el error.
- El usuario puede deshacer la operación.

## Postcondiciones
Los eventos originales se conservan; la operación es reversible.

## Secuencia
```mermaid
sequenceDiagram
  actor U as Usuario
  participant E as Editor
  participant D as Dominio
  U->>E: Seleccionar compás
  E->>D: Calcular intervalos por voz
  D-->>E: Estado y huecos
  U->>E: Completar silencios
  E->>D: Rellenar huecos
  D-->>E: Compás actualizado
  E-->>U: Mostrar diagnóstico actualizado
```
