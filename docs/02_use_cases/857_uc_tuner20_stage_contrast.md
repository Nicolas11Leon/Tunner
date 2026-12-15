# UC-857: Seleccionar tema de escenario

## Actor
Músico.

## Diagrama de casos de uso
```mermaid
flowchart LR
  M[Músico] --> T[Seleccionar tema Stage High Contrast]
  T --> V[Consultar afinador esencial]
```

## Secuencia
```mermaid
sequenceDiagram
  actor M as Músico
  participant P as Selector de temas
  participant V as Afinador
  M->>P: Selecciona Stage High Contrast
  P->>P: Guarda ID
  P->>V: Aplica paleta y tipografía
```

## Precondiciones
La aplicación dispone del catálogo de temas.

## Flujo principal
1. El músico abre el selector y elige el tema.
2. La aplicación guarda la selección y actualiza el visor.

## Alternativas y errores
Al elegir otro tema se recuperan sus estilos. Si la selección no existe,
se conserva el tema actual.

## Postcondiciones
El tema seleccionado se aplica al visor y puede restaurarse al abrir la app.
