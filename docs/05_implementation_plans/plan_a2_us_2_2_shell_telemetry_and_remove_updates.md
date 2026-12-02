# Plan de Implementación: A2-US-2.2 Telemetría real del shell y retiro de Comprobar Actualizaciones

- **ID del Plan:** PLAN-FASE2-SHELL-2026-US22
- **Título de la Implementación:** Telemetría real del shell y retiro de Comprobar Actualizaciones
- **Fase del Proyecto:** Fase 2
- **Estado:** En Progreso
- **ADR Relacionado:** ADR-0090_core_audio_full_duplex_io_and_device_matrix.md
- **Documento Funcional Base:** docs/03_technical_specifications/doc_a2_us_2_2_shell_telemetry_and_remove_updates.md

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Conectar la barra inferior de telemetría y el shell de la estación de trabajo (`StudioDesktopAppShell`) al estado real de la matriz de audio (`IStudioAudioDeviceMatrixPort` / `AudioDeviceMatrixEntity`), eliminando el indicador estático falso y la latencia simulada cuando el motor no está activo o se encuentra en modo fallback sin hardware. Asimismo, eliminar completamente la opción de menú "Comprobar Actualizaciones" para garantizar la conformidad 100% offline-first del proyecto Tunner.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Modificación de `StudioDesktopAppShell` para aceptar y reflejar dinámicamente el estado real del motor DSP y la matriz de audio.
  - Modificación de `MainAppShell` para suscribirse a los cambios de `StudioAudioDeviceMatrixService` y proveer telemetría real.
  - Eliminación total del ítem de menú "Comprobar Actualizaciones" en `StudioDesktopAppShell`.
  - Pruebas unitarias y de regresión en `test/` para verificar el comportamiento sin actualizaciones y con telemetría veraz.
- **Excluido (Out-of-Scope):**
  - Modificaciones en la arquitectura de audio core subyacente de captura.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: ^3.11.x
  - Flutter SDK: Canal estable
- **Riesgo Tecnológico:**
  - Ninguno. Operaciones puras sobre notifiers y entidades inmutables existentes.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Documentación y Planificación
- [x] Redacción del plan de implementación y especificación técnica sin emojis.

### Paso 2: Retiro de Actualizaciones y Enlace de Telemetría en Shell
- [ ] Eliminar de `StudioDesktopAppShell` el elemento de menú "Comprobar Actualizaciones".
- [ ] Actualizar `StudioDesktopAppShell` para enlazar el LED y etiquetas de estado al estado activo real y latencia calculada.

### Paso 3: Conexión en MainAppShell
- [ ] Añadir escucha de `StudioAudioDeviceMatrixService` en `MainAppShell` para refrescar el shell ante cambios de dispositivos o búfer.
- [ ] Pasar el estado veraz de actividad del motor y latencia calculada.

### Paso 4: Pruebas y Validación
- [ ] Ejecución de `flutter test` con cero fallos.
- [ ] Verificación de `flutter analyze` y `dart format`.
