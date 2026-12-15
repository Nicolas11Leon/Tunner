# UC-852 — Buscar un comando

## Actor
Usuario del estudio.

## Casos de uso
```mermaid
flowchart LR
  U[Usuario] --> B((Buscar comando))
  U --> E((Ejecutar resultado))
  E --> B
```

## Precondiciones
La paleta está abierta.

## Flujo principal
Escribir una consulta, seleccionar un resultado y ejecutarlo.

## Alternativas y errores
Una consulta vacía muestra el catálogo filtrado. Sin coincidencias se informa al usuario.

## Postcondiciones
Se ejecuta el comando elegido o se cierra la paleta sin cambios.

## Secuencia
```mermaid
sequenceDiagram
  actor U as Usuario
  participant P as Paleta
  participant R as Ranking
  U->>P: Escribir
  P->>R: Consulta y comandos
  R-->>P: Resultados ordenados
  U->>P: Seleccionar y ejecutar
```
