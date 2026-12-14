# Plan QA-01: Cobertura LCOV de `core/` y `features/` al 90%

- **ID del Plan:** `PLAN-GLOBAL-QA01-2026-01`
- **Título de la Implementación:** Elevar la cobertura de líneas de `lib/core/` y `lib/features/` al 90%
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0325](../04_adrs/0325_qa01_coverage_scope.md)
- **Documento Funcional Base:** [Especificación QA-01](../03_technical_specifications/qa01_lcov_core_features_coverage.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Elevar la cobertura de líneas medida por LCOV en `lib/core/` y `lib/features/` desde una línea base local de `65.104/77.770 (83,71%)` hasta al menos 90%, agregando pruebas que ejecuten comportamiento real y casos de error en rutas de mayor riesgo. La línea base se obtuvo en `qa` con la suite completa: 4.039 pruebas aprobadas y 37 omitidas.

El incremento mínimo requerido con el denominador observado es de 4.889 líneas cubiertas. El CI debe medir explícitamente ambos árboles de código y no sustituir esta meta por el porcentaje de todo `lib/`.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):**
  - Auditar archivos no cubiertos o parcialmente cubiertos en `lib/core/` y `lib/features/`.
  - Agregar pruebas unitarias, de integración o widget donde validen comportamiento observable, priorizando filesystem/packaging, persistencia, audio, importación de partituras y UI crítica.
  - Consolidar LCOV y hacer cumplir el umbral combinado del 90% para `core/` y `features/`.
  - Mantener intactos los límites arquitectónicos y evitar mocks que oculten los efectos que se validan.
- **Excluido (Out-of-Scope):**
  - Inflar cobertura mediante exclusiones, líneas ejecutables ficticias, pruebas que solo invoquen getters o cambios de producción sin justificación.
  - Elevar a 90% módulos ajenos al objetivo (`lib/mcp/`, `lib/app/` u otros fuera de `core/` y `features/`).
  - Cambiar comportamiento funcional o añadir dependencias externas.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Se usa el Flutter estable fijado por el CI (`3.41.9`) y la versión de Dart incluida. No se incorporan dependencias de ejecución. `cross_file` se declara directamente en desarrollo para que los fakes de `PlatformFile` implementen su contrato `XFile` sin depender de exportaciones transitivas.
- **Riesgo Tecnológico:** No introduce FFI ni altera el hilo de audio. Las pruebas widget se mantienen deterministas y con superficies explícitas; los tests puros no requieren Flutter binding.
- **Medición:** Cobertura de líneas LCOV por `LF` y `LH`, con unión de shards por ruta y línea, limitada a fuentes bajo `lib/core/` y `lib/features/`.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Línea base y selección de huecos
- [x] Ejecutar la suite completa y registrar cobertura real por árbol y módulo.
- [ ] Seleccionar grupos de archivos con mayor impacto y rutas críticas verificables.
- [ ] No introducir exclusiones para lograr artificialmente el porcentaje.

### Paso 2: Pruebas de comportamiento
- [ ] Agregar pruebas por lotes pequeños, con escenarios normales, límites y errores para los módulos priorizados.
- [ ] Mantener cada archivo de prueba enfocado y debajo del límite de 700 LOC.
- [ ] Verificar los deltas de cobertura de forma local después de cada lote.

### Paso 3: Gate reproducible
- [ ] Hacer que el analizador LCOV acepte de forma explícita los prefijos objetivo y rechace reportes vacíos/incompletos.
- [ ] Fusionar shards por `SF` y número de línea sin contar líneas dos veces.
- [ ] Configurar el gate de CI a 90% solo cuando la cobertura real alcance el objetivo; el PR no puede dejar la rama `qa` con un gate inalcanzable.

### Paso 4: Verificación y limpieza
- [ ] Ejecutar análisis estático y suite completa con LCOV.
- [ ] Confirmar cobertura combinada >=90%, cobertura por `core/` y `features/` reportada por separado, sin regresiones ni SCC nuevos.
- [ ] Revisar el CI completo en GitHub y corregir cualquier fallo antes del merge.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `origin/qa` en `42c438e08e1a2315f7efeb666c2b8464e8d783f2`.
- **Mitigación Inmediata:** Revertir el commit del PR si las pruebas nuevas revelan regresiones o si el gate de cobertura no es reproducible en runners CI. No bajar el umbral a escondidas: ajustar la especificación y el issue con evidencia si el denominador cambia.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Cobertura de líneas combinada de `lib/core/` + `lib/features/` >=90% en el LCOV fusionado de CI.
- [ ] Reporte muestra cobertura total, por árbol y por archivo, incluyendo denominadores.
- [ ] Suite completa aprobada; `flutter analyze --no-fatal-infos` sin errores.
- [ ] Sin nuevas exclusiones de cobertura ni pruebas que solo ejerciten implementación trivial.
- [ ] Código y documentación cumplen `AGENTS.md`, archivos modificados <=700 LOC y cero SCC nuevos.
- [ ] PR único hacia `qa`, CI verde e issue #810 cerrado con evidencia.
