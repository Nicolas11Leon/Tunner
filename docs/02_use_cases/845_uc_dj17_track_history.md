# UC-845 — Consultar y exportar historial DJ

## Actor y objetivo
El operador DJ consulta las pistas iniciadas durante la sesión y exporta el listado.

```mermaid
flowchart LR
  DJ[Operador DJ] --> H((Consultar historial))
  DJ --> E((Exportar listado))
  E --> H
```

## Precondiciones
La consola DJ está disponible.

## Flujo principal
1. El operador inicia una pista.
2. El sistema registra su primer inicio tras la carga.
3. El operador abre el historial y elige TXT o M3U.
4. El sistema guarda el listado en el workspace e informa el resultado.

```mermaid
sequenceDiagram
  actor DJ as Operador DJ
  participant C as Consola
  participant H as Historial
  participant R as Repositorio
  DJ->>C: Iniciar pista
  C->>H: Registrar inicio
  DJ->>C: Abrir historial y exportar
  C->>H: Generar listado
  C->>R: Guardar archivo
  R-->>C: Resultado
  C-->>DJ: Confirmación
```

## Alternativas y errores
Una pausa seguida de reproducción no crea otra entrada. M3U omite pistas sin ruta. Si no hay entradas exportables o falla la escritura, la consola informa al operador.

## Postcondiciones
El historial permanece disponible durante la sesión; una exportación exitosa queda guardada en el workspace.
