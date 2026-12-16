# Especificación técnica: puerto del motor de audio de la matriz

- **ID del Documento:** DOC-ARCH-2026-AUDIOPORT
- **Título Oficial:** Puerto de motor nativo para matriz de audio
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-11
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor

## 1. Resumen Ejecutivo
La matriz de audio del núcleo opera con un contrato propio, sin depender de clases de una funcionalidad concreta.

## 2. Contexto del Problema y Justificación Teórica
### 2.1 Planteamiento del Problema
Las referencias de la matriz a clases de `features` violan el aislamiento del núcleo y arrastran Flutter al servidor headless.
### 2.2 Fundamento Teórico / Físico / Musical
La inversión de dependencias conserva los comandos DSP y su semántica; no modifica cálculos acústicos.

## 3. Especificación Funcional Detallada
### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** La matriz usa un puerto de motor y un proveedor opcional del mismo, ambos en dominio de audio.
- **REQ-02:** La inyección explícita conserva captura y controles; el proveedor conserva la detección automática anterior.
- **REQ-03:** El adaptador nativo implementa el puerto y el adaptador de salida expone su motor.
### 3.2 Casos de Borde y Condiciones de Error
Sin motor nativo se mantiene el comportamiento en memoria; una inyección explícita prevalece sobre el proveedor.

## 4. Diseño Técnico y Arquitectura de la Solución
### 4.1 Capa de Dominio (Domain Layer)
El puerto extiende el contrato de captura y declara únicamente operaciones usadas por la matriz.
### 4.2 Capa de Infraestructura / Datos (Data Layer)
Los adaptadores FFI y de salida implementan los contratos; la matriz no importa `features`.
### 4.3 Capa de Presentación (Presentation Layer)
Sin cambios visuales.

## 5. Criterios de Rendimiento y Benchmarking
Sin temporizadores adicionales ni trabajo DSP por muestra.

## 6. Plan de Pruebas y Validación (QA)
Probar captura, DSP, dispositivos, detección del proveedor y prioridad de inyección; compilar AOT y ejecutar análisis y regresiones.

## 7. Referencias Técnicas y Bibliografía
Issue ARCH-01 #633; contrato existente `IMasterBusAudioTap`. Validación del cierre: `StudioAudioDeviceMatrixService` importa `INativeAudioEnginePort` y `INativeAudioEngineProvider` desde `core/audio/domain`; no contiene imports directos de `features/audio_synthesizer`. Las dos aristas `coreIsolation` de esa clase se retiraron del allowlist. Pasaron `test/core/architecture/import_graph/import_graph_architecture_test.dart`, `test/core/audio/studio_audio_device_matrix_native_wiring_test.dart` y `flutter analyze` sobre los cuatro archivos relevantes.
