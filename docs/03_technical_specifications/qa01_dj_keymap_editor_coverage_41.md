# DOC-QA01-2026-041: Cobertura del editor de atajos DJ

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-041`
- **Título Oficial:** Cobertura del editor de reasignación de teclas DJ
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor del proyecto

## 1. Resumen Ejecutivo

Esta tranche amplía las pruebas del modal de edición de atajos físicos de la consola DJ. El LCOV oficial del PR #1041 cubre 108/171 líneas; la suite actual abre el modal y comprueba reset/categorías, pero no verifica captura de teclas, filtrado completo ni el cierre/cancelación del diálogo.

Las pruebas usarán `DjConsoleViewModel` y eventos de teclado sintéticos de Flutter. Se validarán las interacciones visibles y los cambios de perfil de teclado sin un teclado físico ni cambios productivos.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Las ramas de captura y reasignación de teclas no están comprobadas directamente. Una regresión en el foco del diálogo o en la propagación del evento podría dejar al usuario sin poder editar atajos desde la interfaz.

### 2.2 Fundamento Teórico / Físico / Musical

No se añaden algoritmos musicales ni temporización acústica. El diálogo acepta eventos `KeyDownEvent` y obtiene la etiqueta de tecla a partir de `LogicalKeyboardKey`; eventos de liberación no producen una asignación.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Cada categoría filtra el conjunto de acciones por su categoría declarada.
- **REQ-02:** La captura ignora `KeyUpEvent`, asigna la tecla en `KeyDownEvent` y cierra el diálogo.
- **REQ-03:** Cancelar cierra la captura sin cambiar el perfil de teclado.
- **REQ-04:** Restablecer vuelve al mapa predeterminado y conserva el flujo de notificación del ViewModel.
- **REQ-05:** Acciones con/sin teclas asignadas muestran su estado de forma observable.

### 3.2 Casos de Borde y Condiciones de Error

- Evento KeyUp seguido de KeyDown; tecla con etiqueta y tecla con etiqueta vacía.
- Asignación de una tecla previamente vinculada a otra acción.
- Categoría sin acciones, cancelar diálogo y restablecimiento repetido.
- Vista desplazada con acción fuera del viewport.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se reutilizan `DjAction`, `DjKeymapProfileEntity` y los métodos públicos de `DjConsoleViewModel`; no se alteran contratos.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

La persistencia predeterminada del ViewModel es no-op o en memoria. No se accede a servicios del sistema ni hardware.

### 4.3 Capa de Presentación (Presentation Layer)

La suite monta `DjKeymapEditorModal` en un `MaterialApp`, maneja eventos mediante `WidgetTester` y comprueba el perfil resultante y el árbol visible.

## 5. Criterios de Rendimiento y Benchmarking

- Sin cambios de producción, dependencias ni rutas de audio.
- Suite bajo 700 LOC; sin esperas activas.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Cubrir filtros de categoría, asignación, liberación y cancelación.
- [ ] Cubrir estado asignado/no asignado y reset.
- [ ] Ejecutar suites focal/regresión, analyzer, formato, LOC y `git diff --check`.
- [ ] Revisar CI, secret scan y LCOV oficiales antes de integrar en `qa`.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/dj_console/presentation/dj_keymap_editor_modal.dart`
2. `lib/features/dj_console/presentation/dj_console_view_model.dart`
3. LCOV oficial del PR #1041: `dj_keymap_editor_modal.dart` 108/171; combinado `core/` + `features/` 74.147/82.886 (89,4566%).
