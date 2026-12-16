# Plan DSP-13A: Decodificador de archivo con ring buffer acotado

## Metadatos del Plan

- **ID del Plan:** `PLAN-DSP-13A-2026-001`
- **Título de la Implementación:** Productor nativo de PCM desde archivo
- **Fase del Proyecto:** Fase 2
- **Estado:** Implementado; PR #905 en revisión
- **ADR Relacionado:** [ADR-0309](../04_adrs/0309_native_file_streaming_producer.md)
- **Documento Funcional Base:** [DOC-DSP-13A-2026-001](../03_technical_specifications/dsp13a_native_file_streaming.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Decodificar archivos de audio por bloques en un productor de fondo y alimentar el ring SPSC nativo por pista, sin cargar la pista completa en PCM y sin ejecutar I/O, asignaciones, locks ni decodificación en el callback de audio.

### 1.2 Límites del Alcance

- **Incluido:** ciclo de vida start/stop del productor; lectura incremental con `ma_decoder`; backpressure con espera del SO; fin de archivo y error observable; sincronización explícita con el render; pruebas nativas de memoria acotada, EOF, parada, error y ausencia de llamadas prohibidas en render.
- **Excluido:** integración Flutter/Dart para DJ (#902); Media Vault (#904); BPM, waveform y análisis; seek/loop; time stretch; streaming de red.

## 2. Análisis de Dependencias y Tecnologías

- **SDK y librerías:** C11 y la versión vendorizada existente de miniaudio; sin nuevas dependencias.
- **Riesgo tecnológico:** usa `ma_decoder` desde un hilo trabajador y cambia el contrato interno del ring; el audio callback sigue siendo consumidor único sin bloqueo.
- **Plataformas:** respetar las abstracciones de hilo y espera ya soportadas por el motor/CMake para Windows, Apple, Linux y Android; no introducir APIs sin implementación en todas las plataformas objetivo.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Contrato y documentación

- [x] Formalizar requisitos, límites y transición de estados.
- [x] Registrar ADR, especificación y caso de uso.

### Paso 2: Infraestructura nativa

- [x] Separar la escritura del ring del cambio de estado de pista.
- [x] Añadir productor por pista con lectura PCM incremental y espera sin busy-wait cuando el ring esté lleno.
- [x] Registrar el módulo en los manifiestos CMake y Dart Native Assets; validar ambos en test de configuración.
- [x] Sincronizar parada, error, EOF y destrucción sin liberar el decoder mientras el trabajador lo usa.
- [x] Garantizar que render consuma bloques disponibles y complete con silencio sin bloquear.

### Paso 3: Pruebas y verificación

- [x] Probar WAV sintético, EOF y reinicio tras stop. FLAC y archivo corrupto quedan diferidos; ver seguimiento DSP-13B.
- [x] Probar pista con 50 MiB de payload y verificar que el buffer residente no supera el ring más staging fijo documentado.
- [x] Probar stop bajo backpressure; el guard realtime de CI comprueba ausencia de alloc/free y mutex en render. I/O y render con fuente de archivo se validan en DSP-13B #912.
- [x] CI #1105: Linux/Android, build Linux, pruebas nativas y secret scan #122 en verde. macOS/Windows no forman parte de las plataformas ejecutadas por este workflow.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** base `ee741382093e07cfdd7a2906eb47e38a20f501fb`.
- **Mitigación:** revertir el commit de productor y conservar el camino existente de carga completa hasta integrar #902.

## 5. Criterios de Aceptación

- [x] Ring y buffers PCM de staging tienen tamaño fijo independiente de la duración del archivo.
- [x] El callback no hace I/O, decodificación, asignaciones, locks ni espera.
- [x] El productor duerme/yield al SO durante backpressure y termina en un plazo acotado tras stop.
- [x] EOF/stop/restart son probados y el API expone estado EOF/error. El test de error de apertura queda en DSP-13B #912.
- [x] Documentación, suite nativa y CI quedan verdes.

## Trabajo diferido

- DSP-13B: pruebas FLAC/corruptos, seek/loop con aislamiento por generación y validación específica de las plataformas Apple/Windows cuando se incorporen a CI.
