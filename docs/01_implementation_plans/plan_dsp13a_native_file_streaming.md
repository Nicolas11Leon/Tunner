# Plan DSP-13A: Decodificador de archivo con ring buffer acotado

## Metadatos del Plan

- **ID del Plan:** `PLAN-DSP-13A-2026-001`
- **Título de la Implementación:** Productor nativo de PCM desde archivo
- **Fase del Proyecto:** Fase 2
- **Estado:** En Progreso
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

- [ ] Separar la escritura del ring del cambio de estado de pista.
- [ ] Añadir productor por pista con lectura PCM incremental y espera sin busy-wait cuando el ring esté lleno.
- [ ] Registrar el módulo en los manifiestos CMake y Dart Native Assets; validar ambos en test de configuración.
- [ ] Sincronizar parada, error, EOF y destrucción sin liberar el decoder mientras el trabajador lo usa.
- [ ] Garantizar que render consuma bloques disponibles y complete con silencio sin bloquear.

### Paso 3: Pruebas y verificación

- [ ] Probar WAV sintético y formato comprimido admitido, lectura parcial y EOF.
- [ ] Probar pista mayor de 50 MB con memoria PCM residente limitada al ring más buffers fijos documentados.
- [ ] Probar stop/error en concurrencia y verificar no-I/O/no-alloc/no-lock en callback.
- [ ] Ejecutar pruebas nativas, `git diff --check`, builds multiplataforma disponibles y CI.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** base `ee741382093e07cfdd7a2906eb47e38a20f501fb`.
- **Mitigación:** revertir el commit de productor y conservar el camino existente de carga completa hasta integrar #902.

## 5. Criterios de Aceptación

- [ ] Ring y buffers PCM de staging tienen tamaño fijo independiente de la duración del archivo.
- [ ] El callback no hace I/O, decodificación, asignaciones, locks ni espera.
- [ ] El productor duerme/yield al SO durante backpressure y termina en un plazo acotado tras stop.
- [ ] EOF, error y estado de reproducción son deterministas y probados.
- [ ] Documentación, suite nativa y CI quedan verdes.
