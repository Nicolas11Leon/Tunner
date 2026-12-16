# Plan QA-01 #30: acciones de la paleta universal

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-QA01-COMMAND-CATALOG-2026-30`
- **Título de la Implementación:** Pruebas de comportamiento del catálogo de comandos
- **Fase del Proyecto:** `Global`
- **Estado:** `En Progreso`
- **ADR Relacionado:** N/A; no se altera arquitectura, dependencias ni contratos.
- **Documento Funcional Base:** [Especificación del catálogo de comandos](../03_technical_specifications/qa01_command_catalog_coverage_30.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Aumentar la cobertura basada en comportamiento de `StudioCommandCatalogBuilder`, cuyo LCOV oficial en el SHA `d025eb54cab9d34380cc68602ad8cc18f73b0629` es 74/142 líneas (52,1%), con aserciones sobre efectos visibles de los comandos.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Pruebas de acciones de transporte, práctica, BPM, grabación, navegación, calibración A4, Tap Tempo, callbacks simples de interfaz y feedback de guardado.
- **Excluido (Out-of-Scope):** Cambios de producción, acceso a hardware real, alteraciones DSP/FFI, dependencias nuevas y pruebas redundantes de rutas modales cubiertas por suites propias.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart fijados por el repositorio; no se añaden paquetes.
- **Riesgo Tecnológico:** Sin FFI, cambios de arquitectura o impacto en el hilo de audio. Solo se ejecuta en `flutter_test`.

## 3. Plan Paso a Paso de Ejecución

1. Inspeccionar el contrato público de cada acción y reutilizar los fakes existentes.
2. Añadir tests focalizados que construyan el catálogo en contexto Flutter y comprueben el efecto real de cada comando, incluido abrir y cerrar Tap Tempo.
3. Cubrir las ramas de estado y los caminos de éxito/error que puedan observarse por APIs públicas.
4. Ejecutar suite focal, análisis, formato, control de LOC y `git diff --check`; revisar el delta LCOV.
5. Abrir una PR hacia `qa`, analizar cada check CI y sus logs; corregir fallos reproducibles y volver a ejecutar solo los jobs fallidos cuando aplique.
6. Integrar cuando CI esté verde y registrar el LCOV post-merge.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `d025eb54cab9d34380cc68602ad8cc18f73b0629`.
- **Mitigación Inmediata:** Revertir el commit de la PR si las pruebas introducen inestabilidad sin una corrección segura.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Los casos cubren efectos observables y ramas de estado sin afirmar detalles privados.
- [x] Suite focal 4/4; junto con las pruebas existentes, 6/6. Análisis, formato y límite de 700 LOC pasan.
- [x] En medición focal comparable del mismo checkout, cobertura del catálogo sube de 70/140 a 99/140 (+29 líneas). La línea base de CI completo es 74/142.
- [x] `git diff --check` pasa. CI #1030 está completamente verde; su LCOV oficial registra `core/` 16.668/18.608, `features/` 57.005/64.278, combinado 73.673/82.886 (88,8847%), +31 líneas netas; restan 925.
- [ ] Integrar en `qa` y confirmar CI post-merge.
- [ ] CI y escaneo de secretos están verdes; PR integrada en `qa`.
- [ ] Issue #810 permanece abierta mientras la cobertura combinada sea menor a 90%.
