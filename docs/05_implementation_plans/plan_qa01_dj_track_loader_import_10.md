# Plan de implementación: importación local del selector de pistas DJ

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-QA01-2026-10`
- **Título de la Implementación:** Despacho y cobertura de acciones de importación local DJ
- **Fase del Proyecto:** `Global`
- **Estado:** `En Progreso`
- **ADR Relacionado:** `N/A`; no hay cambio de arquitectura ni dependencia.
- **Documento Funcional Base:** [Especificación técnica](../03_technical_specifications/qa01_dj_track_loader_import_10.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Corregir los callbacks inactivos de “EXAMINAR ARCHIVO” y “CARGAR” y aumentar la cobertura real de la importación local del selector DJ. La línea base post-merge CI #1532 de `dj_track_loader_modal.dart` es 62/133 (46,62%).

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido:** corrección de dos callbacks de presentación; pruebas de widget para WAV local y ruta manual; documentación del plan maestro.
- **Excluido:** cambios al motor de audio, análisis BPM, transcodificador, presets o contratos de dominio.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** versiones fijadas por el proyecto; no se agregan paquetes.
- **Riesgo Tecnológico:** sin FFI ni cambios al hilo de audio. Los tests usan un gateway en memoria y Flutter Test.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (Modelos Matemáticos y Entidades Puras)

- [x] Confirmar los contratos existentes de gateway y transcodificación.
- [x] Mantener sin cambios la capa de dominio.

### Paso 2: Capa de Infraestructura / Datos (Servicios y Hardware)

- [x] Usar bytes WAV sintéticos y un gateway de prueba; excluir hardware real.

### Paso 3: Capa de Presentación (ViewModels y UI Canvas)

- [x] Invocar los callbacks de selector y ruta desde los botones correspondientes.
- [x] Añadir pruebas observables para WAV seleccionado y ruta manual.
- [x] Comprobar la entrada vacía.

### Paso 4: Pruebas, Verificación y Limpieza

- [x] Pruebas focales 8/8 y regresiones DJ pertinentes 5/5.
- [x] `flutter analyze --no-pub` limpio.
- [x] LCOV focal unido a CI #1532: modal 62/133 → 104/133 (+42); contenido +2 líneas.
- [x] Formato y `git diff --check` limpios.
- [x] Registrar el artefacto de CI #1533: 73.584/82.886 (88,7774%), +48 líneas netas; faltan 1.014. El modal se mide en 104/133 y el contenido en 244/248.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `qa` en `982aa720b7718034b650314b2d8d23fd5ec4377f`.
- **Mitigación Inmediata:** revertir la corrección de los callbacks y retirar las pruebas; no se cambian contratos ni dependencias.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Cumplir `AGENTS.md`; todos los archivos nuevos quedan por debajo de 700 LOC.
- [ ] Las pruebas de importación local, suite regresiva y análisis estático pasan.
- [x] CI #1533 y secret scan #557 pasan antes del merge a `qa`.
- [ ] Confirmar CI post-merge y hash de integración.
- [ ] El plan maestro registra la cobertura oficial y #810 permanece abierta mientras el combinado sea menor a 90%.
