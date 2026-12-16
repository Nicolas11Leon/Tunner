# Especificación técnica: interacciones del panel de deck de la workstation DJ

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-29`
- **Título Oficial:** Validación de interacciones del panel de deck de la workstation DJ
- **Estado:** `Draft`
- **Fecha de Creación:** `2026-12-16`
- **Última Modificación:** `2026-12-16`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

Esta tranche añade pruebas de widget para controles reales del deck DJ que no tienen aserciones específicas. Las pruebas comprobarán aislamiento de mute/volumen, reset de pitch, sincronización, cancelación del editor Beatgrid y cuatro acciones de carga rápida mediante el `DjConsoleViewModel` usado por la interfaz.

El alcance es de cobertura basada en comportamiento. No se prevé cambiar producto; si una prueba descubre una acción UI rota, ese defecto se documentará y corregirá dentro de esta misma tranche.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

La suite de interfaz de la consola valida reproducción, sincronización, crossfader y algunos efectos, pero no afirma el efecto de los controles de volumen, pitch y carga rápida del panel. El LCOV post-merge #1535 mide `dj_workstation_deck_panel.dart` en 170/253 líneas (67,19%; 83 pendientes) y el combinado `core/` + `features/` en 73.584/82.886 (88,7774%; faltan 1.014 líneas cubiertas para llegar al 90%).

### 2.2 Fundamento Teórico / Físico / Musical

No se añade un algoritmo musical ni se alteran magnitudes de audio. Las pruebas validan los cambios de estado observables en el view model después de interacciones explícitas.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** El control de volumen cambia el volumen del deck seleccionado sin mutar el deck opuesto.
- **REQ-02:** La acción de mute/unmute alterna el volumen del deck elegido entre cero y volumen completo, sin mutar el otro deck.
- **REQ-03:** El pitch se restablece a 1,0 solo en el deck elegido mediante la acción RESET.
- **REQ-04:** Sync cambia el estado del deck A y el editor Beatgrid puede abrirse y cancelarse sin aplicar cambios.
- **REQ-05:** Cada uno de los cuatro chips rápidos carga una pista nueva en Deck A y conserva sin cambios el título de Deck B.
- **REQ-06:** El selector rápido actualiza la pista y muestra feedback de éxito.

### 3.2 Casos de Borde y Condiciones de Error

- El valor inicial de volumen debe permanecer dentro del rango aceptado por el control.
- Los controles de Deck A y Deck B deben permanecer aislados.
- Los tests fijan tamaño de viewport y desplazan la interfaz hasta el control antes de interactuar para evitar taps fuera de pantalla.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

No se modifica el dominio. Las aserciones usan `DjConsoleViewModel` y sus entidades de deck.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

No se accede a hardware ni a archivos. Se utiliza el `DjPerformanceOrchestrator` de pruebas existente.

### 4.3 Capa de Presentación (Presentation Layer)

Las pruebas montan `DjStudioWorkstationView` con `StudioThemeScope`, localizan los controles de `DjWorkstationDeckPanel`, ejecutan acciones y validan el estado observable.

## 5. Criterios de Rendimiento y Benchmarking

No se modifica el procesamiento ni el ciclo de audio. Los presets usan las rutinas de demo existentes en el test; no se introduce espera activa.

## 6. Plan de Pruebas y Validación (QA)

- [x] Validar mute/restauración de volumen y aislamiento entre decks.
- [x] Validar reset de pitch solo en el deck seleccionado.
- [x] Validar cuatro cargas rápidas, menú de géneros, Sync y apertura/cancelación de Beatgrid.
- [x] Suite focal 5/5, análisis estático y formato limpios; LOC de la suite focal bajo 700.
- [x] LCOV local focal: 220/253; +54 líneas que no estaban cubiertas en el LCOV oficial #1535.
- [x] LCOV consolidado de CI #1029: `core/` 16.668/18.608 (89,5744%), `features/` 56.974/64.278 (88,6369%) y combinado 73.642/82.886 (88,8473%); `dj_workstation_deck_panel.dart` queda en 224/253.
- [x] CI y secret scan pasaron. El primer benchmark DSP-05 macOS mostró variación en el p50 con fuentes nativas idénticas; el rerun del job concluyó verde.
- [ ] Comparar LCOV focal y consolidado de CI con el reporte post-merge #1535.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/dj_console/presentation/widgets/dj_workstation_deck_panel.dart`
2. `lib/features/dj_console/presentation/dj_studio_workstation_view.dart`
3. `test/features/dj_console/presentation/dj_workstation_deck_panel_coverage_test.dart`
4. LCOV de CI #1535 y #1533.
