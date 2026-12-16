# UC-814: Medir y exigir cobertura LCOV de `core/` y `features/`

## Diagrama de Casos de Uso

```mermaid
flowchart LR
  Dev[Desarrollador] -->|abre o actualiza PR| CI((CI de GitHub Actions))
  CI --> Tests[Ejecutar shards de pruebas]
  Tests --> LCOV[Generar reportes LCOV]
  LCOV --> Merge[Unir líneas por archivo y línea]
  Merge --> Scope[Filtrar core/ y features/]
  Scope --> Report[Publicar porcentajes y denominadores]
  Report --> Gate{Cobertura >= 90%}
  Gate -->|sí| Pass[Permitir completar CI]
  Gate -->|no o LCOV inválido| Fail[Fallar gate con diagnóstico]
```

## Diagrama de Flujo / Secuencia

```mermaid
sequenceDiagram
  actor Dev as Desarrollador
  participant GH as GitHub Actions
  participant Shards as Cuatro shards Flutter
  participant Merge as Fusionador LCOV
  participant Gate as Verificador QA-01
  Dev->>GH: Abre o actualiza PR hacia qa
  GH->>Shards: Ejecuta tests con --coverage
  Shards-->>GH: Publica lcov.info por shard
  GH->>Merge: Descarga artefactos disponibles
  Merge->>Merge: Normaliza SF y une DA por línea
  Merge->>Gate: Entrega LCOV fusionado
  Gate->>Gate: Filtra core/ y features/, calcula LH/LF
  alt Reporte válido y cobertura >=90%
    Gate-->>GH: PASS con desglose y denominadores
    GH-->>Dev: CI de cobertura aprobado
  else Reporte incompleto, inválido o <90%
    Gate-->>GH: FAIL con causa y porcentaje actual
    GH-->>Dev: Corregir pruebas o artefactos faltantes
  end
```

## Precondiciones

- El PR tiene como base la rama `qa`.
- Todos los shards configurados generan y suben sus artefactos LCOV.
- El checkout contiene fuentes que corresponden al mismo commit probado.

## Postcondiciones

- El reporte combinado muestra cobertura global, por árbol y denominadores.
- El gate aprueba solo si el reporte es válido y el combinado alcanza 90%.
- Un fallo indica si faltan artefactos, registros válidos o líneas cubiertas.

## Flujo Principal

1. GitHub Actions ejecuta la suite de cada shard con cobertura habilitada.
2. Los artefactos se descargan y fusionan por ruta de fuente y número de línea.
3. El verificador descarta rutas fuera de `lib/core/` y `lib/features/`.
4. El verificador calcula `100 * LH / LF`, deduplicando las líneas del denominador.
5. CI publica el detalle total y por cada árbol.
6. El gate termina en PASS si la cobertura combinada es al menos 90%.

## Flujos Alternativos / de Error

- **A1 — Falta un shard:** el merge detecta menos artefactos de los esperados y falla con el nombre del shard faltante.
- **A2 — LCOV vacío o malformado:** el verificador falla y reporta el archivo o contador inválido.
- **A3 — Cobertura bajo el mínimo:** publica `LH/LF`, porcentaje y déficit respecto del 90%; CI falla.
- **A4 — Ruta fuera de alcance:** ignora el registro y no lo añade al denominador.
- **A5 — Línea repetida entre shards:** fusiona contadores por línea y la cuenta una vez como línea ejecutable.
