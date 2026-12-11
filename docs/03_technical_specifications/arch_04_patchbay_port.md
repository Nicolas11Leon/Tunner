# Especificación técnica: puerto de audio del patchbay

- **ID del Documento:** `DOC-ARCH-2026-PATCHBAYPORT`
- **Título Oficial:** Aislamiento del dominio del patchbay mediante puerto de audio
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-11
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor

## 1. Resumen Ejecutivo

`StudioPatchbayRoutingService` recibe comandos de audio por medio de `IPatchbayAudioSink`, un contrato definido en `core/channels/domain`. El servicio de dominio no crea el adaptador FFI ni la matriz de infraestructura. La composición de la aplicación inyecta el adaptador cuando hay audio disponible y las pruebas pueden sustituirlo por un doble.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El allowlist de import graph aún registra dependencias directas desde `StudioPatchbayRoutingService` hacia el motor FFI y la matriz de infraestructura. La implementación actual usa `IPatchbayAudioSink`; esas excepciones deben retirarse después de verificar el grafo real.

### 2.2 Fundamento Teórico / Físico / Musical

El puerto solo transporta comandos de control (ganancia, mute y rutas). No procesa PCM, no añade latencia al callback y no cambia fórmulas DSP.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** El servicio de dominio depende de `IPatchbayAudioSink` y no importa implementaciones de datos o infraestructura.
- **REQ-02:** La composición inyecta un adaptador cuando el backend nativo está disponible.
- **REQ-03:** La ausencia del adaptador conserva la operación headless del patchbay.

### 3.2 Casos de Borde y Condiciones de Error

Con `audioSink == null`, los comandos de audio se omiten y el patchbay conserva su estado de dominio. El contrato debe seguir siendo sustituible por un fake en pruebas.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

`IPatchbayAudioSink` define la superficie mínima de comandos. `StudioPatchbayRoutingService` solo almacena el puerto opcional y lo invoca desde operaciones de dominio.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

El adaptador concreto vive fuera de `core/channels/domain` y delega a los componentes de audio ya existentes. La composición decide si puede inyectarlo.

### 4.3 Capa de Presentación (Presentation Layer)

Sin cambios; la presentación continúa comunicándose mediante la interfaz del servicio de patchbay.

## 5. Criterios de Rendimiento y Benchmarking

El puerto añade una llamada de control por operación y no participa en el procesamiento muestra a muestra. No crea timers ni asignaciones en el callback de audio.

## 6. Plan de Pruebas y Validación (QA)

- [x] Ejecutar `import_graph_architecture_test.dart` y comprobar el retiro de deuda del patchbay.
- [x] Ejecutar las pruebas de `StudioPatchbayRoutingService`.
- [x] Ejecutar análisis estático del proyecto: `flutter analyze --no-pub` sin incidencias.

## 7. Referencias Técnicas y Bibliografía

1. `lib/core/channels/domain/i_patchbay_audio_sink.dart`.
2. ADR: [Puerto de audio para el patchbay](../04_adrs/arch_04_patchbay_port.md).
