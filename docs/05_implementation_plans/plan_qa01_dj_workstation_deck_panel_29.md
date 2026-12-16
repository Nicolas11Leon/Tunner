# Plan QA-01 #29: controles del panel de deck DJ

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-QA01-DJ-DECK-2026-29`
- **Título de la Implementación:** Pruebas de interacción del panel de deck DJ
- **Fase del Proyecto:** `Global`
- **Estado:** `En Progreso`
- **ADR Relacionado:** N/A; se preservan arquitectura y contratos existentes.
- **Documento Funcional Base:** [Especificación del panel DJ](../03_technical_specifications/qa01_dj_workstation_deck_panel_29.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Aumentar la cobertura real de `DjWorkstationDeckPanel` con pruebas widget que accionen los controles de mezcla y confirmen cambios de estado observables.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Pruebas de mute/volumen, pitch/reset, Sync, Beatgrid y presets rápidos del deck.
- **Excluido (Out-of-Scope):** Cambios de DSP, FFI, hardware, transporte, sincronización de audio y estilos visuales.

La línea base post-merge de CI #1535 es 73.584/82.886 (88,7774%) combinando `core/` + `features/`; `dj_workstation_deck_panel.dart` está en 170/253 líneas (67,19%).

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart fijados por el repositorio; sin nuevas dependencias.
- **Riesgo Tecnológico:** No introduce FFI ni afecta el hilo de audio. Solo se ejecuta bajo `flutter_test`.

## 3. Plan Paso a Paso de Ejecución

1. Añadir casos de widget en una suite focal dedicada bajo el límite de 700 LOC.
2. Ejecutar los casos focales e inspeccionar cualquier fallo como evidencia de producto, no como fallo a silenciar.
3. Ejecutar análisis estático, formato y `git diff --check`; comparar LCOV focal contra el reporte post-merge.
4. Abrir una PR draft a `qa`, revisar CI y escaneo de secretos, y fusionar tras el verde.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `fdc4a05015ea0f0f3d005d580da7c2787075a841`.
- **Mitigación Inmediata:** Revertir el commit de la PR si una prueba revela regresión no resoluble en la tranche.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Las interacciones prueban cambios de estado aislados por deck.
- [x] Tests focales (5/5), análisis, formato y LOC pasan.
- [x] LCOV focal alcanza 220/253 líneas; agrega 54 líneas nuevas frente al LCOV oficial #1535.
- [x] LCOV consolidado CI #1029: 73.642/82.886 (88,8473%); `dj_workstation_deck_panel.dart` 224/253; +58 líneas globales frente a #1535; quedan 956 líneas cubiertas para 90%.
- [x] CI y secret scan pasan; el rerun DSP-05 macOS también pasó.
- [ ] Integrar la PR en `qa` y comprobar CI post-merge.
