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
2. Compila el mismo harness AOT para ambas revisiones y ejecuta cinco rondas alternadas.
3. Valida cada JSON, comprueba que no hubo pérdidas y compara medianas p50 con umbrales de 20% y 10 µs; p95 se incluye en el reporte como diagnóstico.
4. Publica métricas, deltas, estado y JSON de cada ronda.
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
  CI->>B: Compilar benchmark base
  CI->>H: Compilar benchmark head
  loop Cinco rondas alternadas
    CI->>B: Ejecutar base
    B-->>CI: JSON base
    CI->>H: Ejecutar head
    H-->>CI: JSON head
  end
  CI->>C: Validar y comparar medianas p50
  C-->>S: Reporte y JSON
  C-->>CI: estado del gate
```
