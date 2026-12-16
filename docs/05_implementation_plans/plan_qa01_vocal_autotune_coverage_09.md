# Plan de implementación: cobertura A/B de Vocal AutoTune

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-QA01-2026-09`
- **Título de la Implementación:** Cobertura de transiciones A/B y presets de Vocal AutoTune
- **Fase del Proyecto:** `Global`
- **Estado:** `En Progreso`
- **ADR Relacionado:** `N/A`; no se modifica arquitectura ni se seleccionan dependencias.
- **Documento Funcional Base:** [Especificación técnica](../03_technical_specifications/qa01_vocal_autotune_ab_coverage_09.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Aumentar la cobertura de `lib/features/vocal_autotune/presentation/vocal_autotune_modal.dart`, que en LCOV CI #1527 registra 392/471 líneas (83,23%), verificando transiciones wet/dry accesibles al usuario.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido:** pruebas widget de bypass A/B, conservación de mezcla húmeda, selección de preset y ajustes Dry/Wet/formantes; actualización del plan maestro.
- **Excluido:** cambios de DSP, estado de producción, APIs públicas, dependencias, archivos nativos y audio físico.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** versiones fijadas por el proyecto; no se agregan paquetes.
- **Riesgo Tecnológico:** no introduce FFI ni modifica el bucle de audio. Las pruebas usan Flutter Test y el `TunerViewModel` existente.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (Modelos Matemáticos y Entidades Puras)

- [x] Inspeccionar la configuración inmutable de AutoTune y la línea base de CI.
- [x] Confirmar que la brecha corresponde a presentación y no requiere cambios de dominio.

### Paso 2: Capa de Infraestructura / Datos (Servicios y Hardware)

- [x] Mantener fuera de alcance audio, hardware, servicios y transcodificación.

### Paso 3: Capa de Presentación (ViewModels y UI Canvas)

- [x] Añadir pruebas widget para bypass A/B, restauración de mezcla, cambio de preset, slider Dry/Wet y preservación de formantes.
- [x] Afirmar estado observable y valores de configuración públicos.

### Paso 4: Pruebas, Verificación y Limpieza

- [x] Suite focal: 12/12; aumento focal alineado con CI #1527 de 392/471 a 402/471 (+10 líneas).
- [ ] Ejecutar `flutter analyze --no-pub`, formato y `git diff --check`.
- [x] `flutter analyze --no-pub`, formato y `git diff --check` limpios.
- [x] LCOV focal comparado con línea base CI #1527; artefacto global CI #1530: 73.540/82.886 (88,7243%), quedan 1.058 líneas. El job macOS aún está ejecutándose.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** base `qa` en `73b49d1824686a72a45c7bc27215a48f507e8d1e`.
- **Mitigación Inmediata:** retirar las pruebas y documentos de esta tranche; no hay cambios previstos de producción.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Cambios adheridos a `AGENTS.md`; archivos nuevos por debajo del límite de 700 LOC.
- [ ] Pruebas focales y análisis estático aprobados.
- [ ] CI completa y secret scan verdes en el PR.
- [ ] PR integrado en `qa`; issue #810 permanece abierta mientras la cobertura combinada sea menor a 90%.
