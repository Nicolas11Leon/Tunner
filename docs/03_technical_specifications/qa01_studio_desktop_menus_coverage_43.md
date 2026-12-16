# DOC-QA01-2026-043: Cobertura de menús del shell de escritorio

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-043`
- **Título Oficial:** Cobertura de los menús del shell de escritorio
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor del proyecto

## 1. Resumen Ejecutivo

`StudioDesktopMenus` construye las acciones de los menús Tunner, Archivos, Workspace, View y Window, además del diálogo de información. El LCOV oficial de PR #1043 cubre 103 de 163 líneas ejecutables y no hay una suite directa del componente. La prueba del diálogo reveló que la fila de cabecera desborda el ancho máximo del diálogo cuando la etiqueta de versión no cabe. La tranche añade una corrección de layout con texto flexible, además de pruebas widget que verifican activación de callbacks y transiciones del controlador.

Las pruebas montarán cada menú con `StudioDesktopShellProps` y `StudioDesktopShellController` mínimos, y comprobarán presentación de atajos/iconos, navegación de ventanas y cierre del diálogo.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

La suite actual ejercita el shell en conjunto, pero no valida directamente la selección de cada elemento del constructor de menús. Cambios de etiquetas o valores pueden desconectar acciones como guardar, alternar paneles, abrir preferencias o navegar a una pestaña.

### 2.2 Fundamento Teórico / Físico / Musical

No hay cálculos acústicos ni temporización musical en este componente. Las acciones de Window resuelven identificadores contra `StudioWorkspaceTabSpec.canonicalTabs`; el controlador actualiza estado local mediante `updateState`.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Los menús Tunner, Archivos y Workspace invocan el callback opcional correspondiente al elemento seleccionado.
- **REQ-02:** El menú View invoca acciones externas o conmuta sidebar, split y command prompt a través del controlador.
- **REQ-03:** El menú Window navega al índice especificado para la pestaña seleccionada.
- **REQ-04:** Los elementos muestran accesos directos e iconos opcionales; “Acerca de Tunner” presenta su encabezado sin overflow horizontal, muestra versión y se cierra con el botón Cerrar.

### 3.2 Casos de Borde y Condiciones de Error

- Callback opcional ausente no produce error.
- Menú alternado muestra el estado correspondiente del command prompt.
- Item sin shortcut y item con `StudioIconId` personalizado.
- Diálogo informativo se abre y cierra sin cambiar el estado del shell.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

No se modifican entidades ni contratos. Se reutilizan `StudioWorkspaceTabSpec` y el controlador existente.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Sin acceso a filesystem, audio, red, canales de plataforma ni dependencias externas.

### 4.3 Capa de Presentación (Presentation Layer)

Widget tests con `MaterialApp`, `StudioDesktopMenus`, tokens `studioObsidian` y callbacks de prueba. El texto de la fila About se limita con `Expanded` para permitir wrap dentro del ancho máximo del diálogo.

## 5. Criterios de Rendimiento y Benchmarking

- Sin dependencias ni trabajo de audio. Se permite una corrección visual acotada en el diálogo About para evitar overflow.
- Suite focal bajo 700 LOC, sin esperas activas.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Cubrir callbacks de los cinco menús, transiciones del controlador y diálogo About; verificar que el encabezado envuelve texto sin overflow.
- [ ] Ejecutar suite focal, regresión relacionada, analyzer, formato, límite LOC y `git diff --check`.
- [ ] Revisar CI, secret scan y LCOV oficiales antes de integrar en `qa`.

## 7. Referencias Técnicas y Bibliografía

1. `lib/core/design_system/organisms/studio_desktop_shell/studio_desktop_menus.dart`
2. `lib/core/design_system/organisms/studio_desktop_shell/studio_desktop_shell_controller.dart`
3. `lib/core/design_system/domain/studio_workspace_tab_spec.dart`
4. LCOV oficial del PR #1043: `studio_desktop_menus.dart` 103/163; `core/` + `features/` 74.256/82.886 (89,5881%).
