# UX-11: tooltips con atajos de teclado

## Metadatos del Documento

- **ID del Documento:** `DOC-UX-2026-809`
- **Título Oficial:** Tooltips de descubrimiento para atajos existentes
- **Estado:** Review
- **Fecha de Creación:** 2026-12-12
- **Última Modificación:** 2026-12-12
- **Fase Asociada:** Fase 4
- **Autor / Revisor Principal:** Mantenedor de Tunner

## 1. Resumen Ejecutivo

Las herramientas principales ya cuentan con atajos de teclado, pero algunos controles compactos no los muestran junto a la acción. UX-11 presenta la tecla registrada en sus tooltips para hacer descubribles las funciones profesionales al usar ratón, teclado o tecnologías de asistencia.

## 2. Contexto del Problema y Justificación

### 2.1 Planteamiento

El Quick Action Dock usa `InkWell` personalizados y textos breves; el tooltip genérico no comunica cómo activar la misma acción desde el teclado. Las pestañas móviles tampoco heredan el atajo de navegación de su especificación canónica.

### 2.2 Fundamento

Los mensajes reutilizan la tabla de atajos de `MainShellShortcuts` y las propiedades `windowShortcut` de `StudioWorkspaceTabSpec`. No se infieren ni asignan atajos nuevos.

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** Play/Pausa muestra `Espacio`; Grabar muestra `R`; Tap Tempo muestra `T / B`; Afinador muestra `A`.
- **REQ-02:** El buscador anuncia `Ctrl+K / Cmd+K` y la guía anuncia `Shift+/ o F1`.
- **REQ-03:** Las pestañas móviles y desktop muestran el `windowShortcut` canónico (Alt+1…Alt+6).
- **REQ-04:** Controles fijados por el usuario no anuncian atajos, ya que su destino no tiene una tecla registrada.

### 3.2 Casos de Borde

Si una herramienta no tiene atajo registrado, conserva su tooltip descriptivo actual. Un tooltip no ejecuta acciones y no cambia el orden de foco.

## 4. Diseño Técnico y Arquitectura

### 4.1 Dominio

Se reutilizan entidades inmutables de especificación de pestañas; no se agregan reglas de dominio.

### 4.2 Datos / Infraestructura

Sin cambios.

### 4.3 Presentación

`StudioWorkspaceTabBar` lee `windowShortcut`, `NavigationDestination.tooltip` presenta el mismo valor en móvil y el Quick Action Dock envuelve sus controles `InkWell` con tooltips descriptivos.

## 5. Rendimiento y Benchmarking

No se crean timers, streams ni cómputo por frame. Flutter muestra el tooltip con su comportamiento estándar de hover, pulsación y foco.

## 6. Plan de Pruebas y Validación

- Widget tests verifican el texto de los seis atajos del dock y que las pestañas usan la fuente canónica.
- `flutter analyze --no-pub` y CI completo.

## 7. Referencias

- `lib/features/navigation/presentation/controllers/main_shell_shortcuts.dart`
- `lib/core/design_system/domain/studio_workspace_tab_spec.dart`
