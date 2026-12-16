# DOC-QA01-2026-036: Cobertura del contenedor de acoplamiento del espacio de trabajo

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-036`
- **Título Oficial:** Cobertura de `StudioWorkspaceDockingContainer`
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor del proyecto

## 1. Resumen Ejecutivo

Esta tranche QA-01 amplía las pruebas de comportamiento para el contenedor de acoplamiento del espacio de trabajo. El CI #1554 reporta 304 de 372 líneas ejecutadas; las 68 restantes se concentran en rutas de preset y reinicio, ordenamiento de pestañas, estado maximizado y manipulación de paneles flotantes.

El alcance valida interacciones observables mediante widgets y callbacks existentes. No introduce cambios de arquitectura, dependencias ni comportamiento de producción; cualquier defecto solo se corregirá si un caso reproducible lo demuestra.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Las pruebas existentes verifican zonas de drop, previews direccionales, movimiento entre zonas y ordenamiento de pestañas. El LCOV del artefacto oficial de CI #1554 muestra rutas sin cobertura en la barra de presets, preservación de paneles omitidos por un preset, restablecimiento de la disposición, maximización, y movimiento/redimensionamiento de ventanas flotantes. Estas interacciones alteran el estado de disposición y requieren regresión verificable.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica: el componente coordina layout de interfaz y no procesa audio, señales ni datos musicales.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Aplicar cada preset disponible y emitir la disposición resultante mediante `onLayoutChanged`.
- **REQ-02:** Preservar en el centro los paneles suministrados por la vista que no formen parte del preset.
- **REQ-03:** El reinicio restaura la disposición inicial o la disposición predeterminada y emite `onResetLayout` una vez.
- **REQ-04:** Maximizar un panel presenta su contenido y permite restaurar el espacio de trabajo.
- **REQ-05:** Un panel flotante conserva una posición y tamaño manipulables y permite maximizarse.
- **REQ-06:** El contenido se representa de forma segura cuando no hay paneles o cuando un panel no aporta builder.

### 3.2 Casos de Borde y Condiciones de Error

- Lista vacía de paneles.
- Panel añadido después de definir un preset que no lo incluye.
- Reinicio con disposición inicial explícita y sin disposición inicial.
- Preset aplicado mientras otro panel está maximizado.
- Panel flotante con cambios de tamaño pequeños, grandes o negativos limitados por el componente.
- Builder nulo.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se reutilizan `StudioDockLayoutEntity` y `StudioDockZone`; no se cambia el modelo de disposición.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

No aplica: la tranche no modifica persistencia ni I/O.

### 4.3 Capa de Presentación (Presentation Layer)

Una suite widget independiente conduce `StudioWorkspaceDockingContainer` con paneles de prueba, disposiciones explícitas y callbacks. Las aserciones verifican zonas, tamaños/posiciones observables cuando haya soporte público y efectos del usuario; no dependen de miembros privados.

## 5. Criterios de Rendimiento y Benchmarking

- No cambia renderizado ni asignaciones de producción.
- Las pruebas deben usar tamaños de vista deterministas, limpiar el estado de `tester.view` y completar sin timers persistentes.

## 6. Plan de Pruebas y Validación (QA)

- [x] Cubrir cuatro presets, preservación de panel no incluido y reinicio de disposición.
- [x] Cubrir maximización/restauración por doble clic y redimensionamiento de ventana flotante.
- [x] Suite focal de 180 LOC, cinco pruebas aprobadas; suites de docking relacionadas 8/8.
- [x] Análisis completo limpio, formato y `git diff --check` limpios. LCOV focal aislado: 245/372.
- [x] CI #1558 y secret scan #583 pasaron todos los jobs. LCOV oficial: el contenedor subió 304/372 → 311/372 (+7); combinado `core/` + `features/` 73.960/82.886 (89,2310%), +5 netas frente a #1555.

## 7. Referencias Técnicas y Bibliografía

1. `lib/core/docking/presentation/studio_workspace_docking_container.dart`
2. `lib/core/docking/domain/studio_dock_layout_entity.dart`
3. `test/core/docking/studio_workspace_docking_slide_test.dart`
4. Artefacto LCOV de CI #1554, baseline `304/372`.
