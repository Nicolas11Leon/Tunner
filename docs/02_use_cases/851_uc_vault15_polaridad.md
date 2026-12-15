# UC-851 — Ajustar ganancia y polaridad de un clip

## Actor
Editor de audio.

## Casos de uso
```mermaid
flowchart LR
  E[Editor] --> A((Ajustar ganancia))
  E --> P((Invertir polaridad))
```

## Precondiciones
Hay un clip en la línea temporal.

## Flujo principal
Abrir el menú del clip, editar ganancia o polaridad y guardar.

## Alternativas y errores
Cancelar conserva los valores. Los valores fuera del rango se limitan.

## Postcondiciones
La mezcla utiliza los ajustes guardados y el archivo fuente se conserva.

## Secuencia
```mermaid
sequenceDiagram
  actor E as Editor
  participant U as Menú
  participant V as ViewModel
  participant M as Mezclador
  E->>U: Ajustar clip
  U->>V: Guardar ganancia y polaridad
  V->>V: Actualizar proyecto e invalidar caché
  V->>M: Renderizar mezcla
```
