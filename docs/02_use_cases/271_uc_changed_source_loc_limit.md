# UC-271: Validar límite LOC en archivos fuente modificados

## Metadatos

- **ID:** `UC-271`
- **Estado:** `Review`
- **Actor principal:** CI de pull requests / desarrollador local
- **Sistema:** Tunner repository tooling

## Objetivo

Impedir que un cambio introduzca o amplíe una unidad fuente por encima de 700 líneas.

## Diagrama de Casos de Uso

```mermaid
flowchart LR
  Dev[Desarrollador] -->|ejecuta localmente| Check((Validar LOC modificado))
  PR[Pull request] --> CI[GitHub Actions]
  CI --> Check
  Check -->|resultado| Dev
  Check -->|status check| PR
```

## Precondiciones

- Git está disponible y ambos refs existen.
- El árbol del head contiene el contenido propuesto de cada archivo fuente agregado, modificado o renombrado.

## Flujo Principal

1. El actor provee base y head.
2. El sistema consulta el diff con status y separadores NUL.
3. Omite eliminaciones, documentación y rutas con extensión no fuente.
4. Para renombres toma el path de destino.
5. Cuenta líneas físicas del archivo y compara con el máximo inclusivo de 700.
6. Devuelve éxito si todos los candidatos cumplen; CI publica el check.

## Diagrama de Secuencia

```mermaid
sequenceDiagram
  actor Developer as Desarrollador / PR
  participant Runner as CI o terminal
  participant Git as Git diff
  participant Check as check_loc_limit.py
  Developer->>Runner: refs base y head
  Runner->>Check: --base ref --head ref
  Check->>Git: diff --name-status -z base...head
  Git-->>Check: estados y rutas
  loop archivos candidatos
    Check->>Check: filtrar status/extensión y contar líneas
  end
  alt todos <= 700 LOC
    Check-->>Runner: código 0
  else existe archivo > 700 LOC
    Check-->>Runner: código 1 y rutas/conteos
  else Git/ref/archivo inválido
    Check-->>Runner: código 2 y error
  end
```

## Flujos Alternativos y de Error

- Una eliminación no se abre ni se cuenta.
- Un renombre usa únicamente el destino.
- Sin candidatos fuente, devuelve éxito con mensaje explícito.
- Un fallo Git o una ruta fuente no disponible produce error, nunca un falso verde.

## Postcondiciones

- El resultado refleja el contenido del head para solo archivos fuente cambiados.
- No se altera contenido del producto ni el historial Git.
