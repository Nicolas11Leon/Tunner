# Plan de implementación: Inyección explícita en composition roots de aplicación

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-ARCH-07-2026-001`
- **Título de la Implementación:** `Inyección explícita de logger en composition roots`
- **Fase del Proyecto:** `Global`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR-0292](../04_adrs/0292_explicit_logger_composition_roots.md)
- **Documento Funcional Base:** [DOC-ARCH-2026-82](../03_technical_specifications/DOC_A2_US_8_2_no_service_locator_singletons_fallbacks.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Evitar que los composition roots GUI y headless obtengan el logger a través de un singleton implícito. Cada grafo expone el logger inyectado o creado como default en su frontera de composición.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** `StudioCompositionRoot`, `HeadlessCompositionRoot`, documentación del cambio y una regresión arquitectónica acotada.
- **Excluido (Out-of-Scope):** Cambios de comportamiento de logging, migración de otros singletons fuera de `lib/app/`, rediseño de proveedores Flutter o refactor de features.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** No se añaden dependencias ni cambian versiones de Dart o Flutter.
- **Riesgo Tecnológico:** No introduce FFI ni modifica el hilo principal; el logger sigue siendo síncrono según su contrato existente.

## 3. Plan Paso a Paso de Ejecución

1. [x] Añadir parámetro `IStudioLogger` a la creación del grafo GUI y propagarlo a servicios, view models y propiedad pública.
2. [x] Hacer que el grafo headless reutilice el logger configurable, con un default nuevo en vez del singleton.
3. [x] Añadir una prueba de arquitectura que detecte singleton de logger consultado desde `lib/app/`.
4. [x] Ejecutar analyzer y suites de arquitectura/composición pertinentes.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `bc05b085`.
- **Mitigación Inmediata:** Revertir el commit de este cambio; no requiere migración de datos ni feature flag.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Ningún composition root obtiene `StudioDebugLogger.instance` o `StudioStderrLogger.instance` internamente.
- [x] Logger inyectado usado de forma consistente por todos los servicios creados en el grafo.
- [x] Pruebas de arquitectura y composición relevantes pasan.
- [x] Documentación y ADR actualizados; cero comportamiento funcional nuevo.
