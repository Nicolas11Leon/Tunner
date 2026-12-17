# DOC-QA01-2026-042: Cobertura del controlador del espacio de composición

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-042`
- **Título Oficial:** Cobertura del controlador del espacio de composición
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor del proyecto

## 1. Resumen Ejecutivo

La suite actual de `CompositionWorkspaceController` solo verifica comandos rápidos de compás y tempo. El LCOV oficial de PR #1042 cubre 70 de 130 líneas ejecutables. Esta tranche añadirá pruebas observables para el bucle A-B y la edición de notas sobre el lienzo, sin cambiar lógica de producción.

Las pruebas usarán el controlador, `RealSheetMusicPainter`, un doble del `TunerViewModel` y un coordinador de playback real con un pool de voces de prueba. Se comprobarán los argumentos entregados al ViewModel y la transición del bucle.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Las rutas de selección, escritura, borrado y arrastre de notas, así como la sincronización del bucle A-B, carecen de cobertura directa suficiente. Una regresión podría dejar de guardar la nota seleccionada o desincronizar los puntos de repetición entre la interfaz y el playback.

### 2.2 Fundamento Teórico / Físico / Musical

El lienzo cuantiza la posición horizontal a subdivisiones del compás mediante `RealSheetMusicPainter.resolveTickAtOffset`; la duración seleccionada determina la rejilla y el nombre vertical deriva de la posición respecto al pentagrama. No se incorporan fórmulas ni constantes nuevas. Los índices del coordinador de playback son base cero; los controles del lienzo muestran compases base uno.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Al fijar puntos A y B, el controlador ordena sus medidas y comunica al coordinador los índices base cero.
- **REQ-02:** Limpiar el bucle desactiva el rango en estado y en el coordinador.
- **REQ-03:** En modo escritura, el toque inserta/actualiza la nota cuantizada con duración y accidental seleccionados; el modo silencio usa `--`.
- **REQ-04:** Los modos seleccionar y borrar invocan las operaciones correspondientes al tocar una nota; el arrastre conserva tick/duración y limpia su estado al terminar.
- **REQ-05:** El toque fuera del área de notas en la banda izquierda no inserta una nota.

### 3.2 Casos de Borde y Condiciones de Error

- Punto A posterior a B y punto B anterior a A.
- Toque en la banda de selección, toque vacío, lista vacía, arrastre sin nota objetivo y actualización sin arrastre activo.
- Repetición de la misma nota durante un arrastre y arrastre sobre una nota existente.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se reutilizan `HierarchicalNote` y `ScorePlaybackCoordinator`; no cambian contratos ni entidades.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Las pruebas usan `PolyphonicVoicePool` local y no ejecutan captura, síntesis de audio ni servicios del sistema.

### 4.3 Capa de Presentación (Presentation Layer)

Se llama a los handlers del controlador con eventos Flutter y un `RealSheetMusicPainter` configurado para el caso. Un doble captura las operaciones que recibe el ViewModel.

## 5. Criterios de Rendimiento y Benchmarking

- Sin cambios de producción, dependencias, temporizadores ni rutas DSP.
- Archivo de prueba bajo 700 LOC y sin esperas activas.

## 6. Plan de Pruebas y Validación (QA)

- [x] Cubrir bucle A-B, escritura/silencio, selección/borrado y arrastre.
- [x] Suite focal 5/5, regresiones de composición 4/4, analyzer limpio, formato, límite LOC y `git diff --check` limpios.
- [ ] Revisar CI, secret scan y LCOV oficiales antes de integrar en `qa`.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/workspaces/presentation/controllers/composition_workspace_controller.dart`
2. `lib/features/sheet_music/presentation/real_sheet_music_painter.dart`
3. LCOV oficial post-merge #1572: controlador 70/130; `core/` + `features/` 74.205/82.886 (89,5266%).
