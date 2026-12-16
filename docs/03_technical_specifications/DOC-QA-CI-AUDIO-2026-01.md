# DOC-QA-CI-AUDIO-2026-01 · Diagnóstico de fallos de CI de audio

- **ID del Documento:** `DOC-QA-CI-AUDIO-2026-01`
- **Título Oficial:** Diagnóstico de fallos de CI de audio y arquitectura
- **Estado:** Review
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-11
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Tunner maintainers

## 1. Resumen Ejecutivo

Los runs de CI de las PR actuales mostraron errores de grabación maestra porque `StudioAudioDeviceMatrixService` descartaba servicios inyectados que no fueran la implementación de archivo. También había una aserción de telemetría que fijaba valores distintos a los de la matriz configurada, además de violaciones de arquitectura existentes que no estaban documentadas en el allowlist.

El test del panel DSL además creaba `StudioAudioEngine`, que inicia `AudioPlayer` y requiere un plugin nativo ausente en runners headless. Esta corrección preserva la inyección bajo el contrato del dominio, valida datos de telemetría contra el objeto configurado, aísla el test del plugin y registra la deuda existente para que el gate detecte regresiones nuevas.

## 2. Contexto del Problema y Justificación

### 2.1 Planteamiento del Problema

El constructor recibía `IStudioMasterCaptureService`, pero sustituía implementaciones distintas a `StudioMasterCaptureService` por un escritor a disco. En entornos headless eso ignoraba el fake de memoria y producía falsos resultados o bloqueos de pruebas. La prueba de `dsp status` asumía 44.1 kHz y 512 muestras aunque la matriz usada configuraba otros valores predeterminados.

El gate ARCH-07 también encontraba dependencias preexistentes desde `core/`/`domain/` hacia adaptadores de audio y un ciclo de 34 módulos que no coincidían con el allowlist histórico.

### 2.2 Fundamento

La dependencia de captura se expresa con `IStudioMasterCaptureService`; sample rate y buffer se leen desde `AudioDeviceMatrixEntity`. No se cambian fórmulas DSP ni constantes de audio.

## 3. Especificación Funcional

- **REQ-01:** El servicio de matriz usa la captura provista por inyección o crea el escritor WAV predeterminado si no se provee uno.
- **REQ-02:** El tap nativo se adjunta solamente al servicio concreto que implementa esa extensión.
- **REQ-03:** El test de `dsp status` compara la salida con los valores actuales de la matriz.
- **REQ-04:** El gate ARCH-07 permite únicamente las dependencias/ciclo ya observados y sigue fallando ante cualquier clave nueva.
- **REQ-05:** Las pruebas de widgets que no evalúan reproducción usan un motor de memoria y no inicializan plugins nativos.

## 4. Diseño Técnico y Arquitectura

### 4.1 Capa de Dominio

`IStudioMasterCaptureService` sigue definiendo el contrato sin dependencias nuevas.

### 4.2 Capa de Infraestructura

`StudioAudioDeviceMatrixService` mantiene el contrato inyectado y usa comprobación de tipo solo para conectar el tap maestro opcional del adaptador WAV.

### 4.3 Capa de Presentación

Sin cambios.

## 5. Criterios de Rendimiento y Benchmarking

No se añade procesamiento al callback de audio ni se modifican buffers, latencia, CPU o memoria del camino DSP.

## 6. Plan de Pruebas y Validación

- Pruebas unitarias dirigidas del servicio de matriz, MCP headless y telemetría del kernel.
- Prueba de widget DSL con el motor de audio en memoria.
- Pruebas ARCH-07 de pureza, aislamiento y SCC.
- CI completo en GitHub para confirmar las matrices de integración, compilación y análisis.

## 7. Referencias Técnicas

1. `lib/core/audio/domain/i_studio_master_capture_service.dart`
2. `test/core/architecture/import_graph/architecture_debt_allowlist.dart`
