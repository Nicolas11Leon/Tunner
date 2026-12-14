# UC-813: Detectar regresiones del benchmark DSP-05 en cada PR

## Actor y objetivo

Desarrollador que revisa un PR y necesita ver si cambió el costo DSP/CPU/memoria respecto a su base.

## Precondiciones

- El evento es un pull request hacia `qa` o `main`.
- El benchmark AOT DSP-05 está disponible en los dos commits.
- Runner Linux/macOS puede compilar el artefacto nativo.

## Postcondiciones

- Se publica un resumen Markdown y un artifact con JSON base/head.
- Una regresión fuera del margen queda visible y falla el job.
- Una medición incompleta o corrupta falla con diagnóstico.

## Flujo principal

1. CI obtiene base y head en el mismo runner.
2. Compila y ejecuta el benchmark AOT para cada revisión.
3. Valida las métricas y compara p95 con umbrales de 20% y 10 µs.
4. Publica métricas, deltas, estado y archivos JSON.
5. Marca el job exitoso si no hay regresión material.

## Flujos alternativos / de error

- **A1 — compilación o carga falla:** detener el job y publicar la etapa que falló.
- **A2 — ventana descartada / JSON inválido:** marcar benchmark inválido y fallar.
- **A3 — cambio menor a los dos umbrales:** mostrar el delta sin bloquear.
- **A4 — cambio mayor que ambos umbrales:** marcar regresión y fallar.

## Diagrama de casos de uso

```mermaid
flowchart LR
  reviewer[Revisor del PR] --> report((Consultar reporte))
  workflow[GitHub Actions] --> compare((Comparar benchmark base y head))
  compare --> report
  compare --> gate((Evaluar regresión))
```

## Diagrama de secuencia

```mermaid
sequenceDiagram
  participant CI as GitHub Actions
  participant B as Benchmark base AOT
  participant H as Benchmark head AOT
  participant C as Comparador
  participant S as Step Summary / Artifact
  CI->>B: Compilar y ejecutar en runner
  B-->>CI: JSON base
  CI->>H: Compilar y ejecutar en el mismo runner
  H-->>CI: JSON head
  CI->>C: Validar y comparar p95
  C-->>S: Reporte y JSON
  C-->>CI: estado del gate
```
