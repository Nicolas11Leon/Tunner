# UC-868 — Configuración inicial de audio

## Actor y objetivo
El usuario configura su entrada, salida y perfil de audio al iniciar Tunner.

## Diagrama de casos de uso
~~~mermaid
flowchart LR
  U[Usuario] --> A((Configurar audio))
  U --> B((Omitir guía))
  U --> C((Reabrir desde preferencias))
  C --> A
~~~

## Secuencia
~~~mermaid
sequenceDiagram
  actor U as Usuario
  participant G as Guía
  participant M as Matriz de audio
  participant P as Persistencia
  G->>P: Consultar finalización
  P-->>G: Pendiente
  U->>G: Elegir entrada y salida
  G->>M: Seleccionar dispositivos
  U->>G: Elegir perfil y finalizar
  G->>M: Aplicar perfil
  G->>P: Guardar finalización
~~~

## Precondiciones
La aplicación está abierta y la matriz está disponible.

## Flujo principal
1. Consultar la finalización y mostrar la guía pendiente.
2. Seleccionar entrada y salida disponibles.
3. Seleccionar un perfil y finalizar.
4. Guardar la finalización local.

## Flujos alternativos y de error
- Omitir guarda la finalización sin aplicar cambios adicionales.
- Reabrir desde preferencias inicia la guía de nuevo.
- Si falla una operación, mostrar el error y permitir reintentar.

## Postcondiciones
La guía queda marcada como atendida tras guardar correctamente; la matriz conserva las selecciones aplicadas.
