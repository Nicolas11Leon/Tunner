# Plan DJ-22: Carga file-backed de pistas largas en los decks

## Metadatos del Plan

- **ID del Plan:** `PLAN-DJ-22-2026-001`
- **Título de la Implementación:** Reproducción DJ local con memoria acotada
- **Fase del Proyecto:** Fase 2
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0315](../04_adrs/0315_dj22_file_backed_dj_decks.md)
- **Documento Funcional Base:** [DOC-DJ-22-2026-001](../03_technical_specifications/dj22_file_backed_decks.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Conectar los archivos locales de los Decks DJ al productor DSP-13A para que el playback no lea el archivo completo a bytes y PCM. Analizar tempo en un worker por bloques, conservando el resultado del estimador actual y usando memoria fija respecto a la duración de la pista.

### 1.2 Límites del Alcance

- **Incluido:** selección de path local, API FFI del file stream, playback en Deck A/B, loop/seek/stop, análisis incremental del BPM, metadata de título/duración/waveform resumida, protección frente a cambios rápidos de pista y fallback por bytes sin path.
- **Excluido:** importación persistida de Media Vault (#904), streaming de red, stems, time-stretch alternativo y export/mixdown.

## 2. Análisis de Dependencias y Tecnologías

- **SDK / librerías:** Dart y Flutter fijados por el lockfile; C11 y miniaudio vendorizado de DSP-13A. No se añade dependencia.
- **Riesgo:** la FFI solo inicia/controla el productor; toda lectura y decodificación sucede fuera del callback. El análisis se ejecuta fuera del isolate de UI y mantiene estado acotado.
- **Compatibilidad:** rutas locales existentes usan el grafo nativo cuando está disponible; fuentes de bytes/web siguen usando el camino actual.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Contrato y dominio

- [ ] Definir resultado de análisis con BPM opcional, duración, sample rate y estado/error.
- [ ] Añadir análisis nativo por bloques equivalente al estimador actual: RMS por ventanas de 512 frames, hop de 128 frames, onset half-wave rectified y autocorrelación en el rango 60–180 BPM.
- [ ] Mantener historial limitado al lag máximo y sumas por lag; no retener PCM ni envolvente completa.

### Paso 2: Infraestructura / datos

- [ ] Exponer start/stop/state/seek/loop del productor file-backed mediante bindings FFI.
- [ ] Omitir lectura completa cuando el picker entrega un path local reproducible.
- [ ] Ejecutar decodificación y análisis BPM nativos en un Isolate; descartar el resultado por generación al sustituir o detener una pista.
- [ ] Preservar camino de bytes para web, streams no locales y contenidos embebidos.

### Paso 3: Integración de deck y presentación

- [ ] Conectar carga, metadata, controles de seek/loop, stop y carga del deck opuesto al lifecycle del productor.
- [ ] No exponer un BPM hasta que exista estimación confiable; conservar el BPM suministrado cuando venga del catálogo.
- [ ] Mantener waveform resumida y progreso usando datos de tamaño acotado.

### Paso 4: Verificación

- [ ] Probar WAV/FLAC local >50 MB y comparar BPM incremental con el analizador batch dentro de 1 BPM en fixtures sintéticos.
- [ ] Probar seek/loop/cancel/stop y reemplazo rápido para ambos decks.
- [ ] Probar path inválido, archivo borrado, fuente de bytes y la ruta web.
- [ ] Ejecutar tests DJ/beat tracking, `flutter analyze --no-pub`, guard nativo, import graph y CI completa.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `origin/qa` al iniciar esta rama.
- **Mitigación:** conservar la ruta previa de carga PCM para fuentes sin path; revertir la integración de deck sin retirar DSP-13A ni su API nativa.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Pistas locales de más de 50 MB inician tras precarga acotada; memoria de playback independiente de duración.
- [ ] Análisis de BPM procesa todo el archivo por bloques con estado acotado y error ≤1 BPM en corpus determinista frente a referencia batch.
- [ ] Playback, seek, loop, cancel, stop, deck opuesto y reemplazo rápido cubiertos por pruebas.
- [ ] Sources sin path conservan fallback documentado.
- [ ] CI completa verde y documentación/ADR/UC actualizados.
