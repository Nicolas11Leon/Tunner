# Plan de implementación: gate de imports del patchbay

- **ID del Plan:** PLAN-GLOBAL-ARCH03-2026-01
- **Título de la Implementación:** Regresión de dependencias del patchbay
- **Fase del Proyecto:** Global
- **Estado:** Completado
- **ADR Relacionado:** [ADR-0173](../04_adrs/0173_dj_patchbay_scoped_ids_and_dip_contracts.md)
- **Documento Funcional Base:** [Especificación del bus](../03_technical_specifications/hyperconnectivity_interoperability_bus_specification.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Impedir que el servicio de dominio vuelva a depender directamente de datos o infraestructura, incluso si el allowlist general lo tolera.

### 1.2 Límites del Alcance
- **Incluido:** prueba específica del grafo y actualización de especificación y ADR.
- **Excluido:** cambios funcionales, refactor del puerto existente y modificación de allowlists (#631).

## 2. Análisis de Dependencias y Tecnologías

Se usa el SDK Flutter/Dart y el analizador del repositorio, sin dependencias adicionales ni cambios de ejecución de audio, UI o FFI.

## 3. Plan Paso a Paso de Ejecución

1. Confirmar imports y SCC observados del grafo actual.
2. Documentar el límite arquitectónico existente.
3. Añadir una aserción independiente del allowlist sobre todas las directivas resueltas del servicio.
4. Verificar la prueba, pruebas de patchbay, análisis estático y `git diff --check`.

### Resultado del análisis del grafo

En la base `ad613766` no hay SCC a nivel de archivo, ni SCC de archivo que contenga el servicio. Se observan SCC agregados de 28 features y 29 módulos; la prueba propuesta no afirma eliminarlos.

### Validación ejecutada

Las 22 pruebas del grafo y patchbay seleccionadas pasaron; `flutter analyze --no-pub` no informó problemas y `git diff --check` pasó.

## 4. Estrategia de Rollback

Punto de restauración: `ad613766`. Revertir el commit de este cambio; no modifica el comportamiento de producción.

## 5. Criterios de Aceptación

- El gate rechaza aristas directas hacia `data/` e `infrastructure/`.
- Las regresiones pertinentes pasan y se informa cualquier fallo preexistente.
- Documentación y ADR actualizados; revisión del mantenedor en el PR.
