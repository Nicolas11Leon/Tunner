# Documentación Técnica: PERF-US-3.2 Offload Stems Export, Media Import, and Vault Persistence to Isolate

- **ID del Documento:** `DOC-PERF-US-3.2-2026-01`
- **Título Oficial:** `Offloading Heavy Synchronous Operations to Background Isolates`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-07`
- **Fase Asociada:** `Fase de Rendimiento (Phase 3)`
- **Autor / Revisor Principal:** `Performance Engineering Subagent`

---

## 1. Resumen Ejecutivo
Este documento detalla la arquitectura y el diseño para descargar operaciones síncronas pesadas (exportación de stems y MIDI, importación de bytes multimedia, y persistencia del catálogo en disco) fuera del hilo principal de interfaz de usuario en la aplicación **Tunner**, asegurando fluidez de 60/120 FPS y el cumplimiento de los objetivos de latencia y no-bloqueo.

---

## 2. Contexto del Problema y Justificación
Las operaciones de procesamiento de archivos de audio, conversión de formatos de partituras/stems y serialización JSON de catálogos extensos en el Media Vault consumen ciclos significativos de CPU. Ejecutar estas operaciones sincrónicamente en el hilo principal provoca tirones (jank) en la interfaz gráfica.

---

## 3. Especificación Técnica de la Solución
Se emplea `Isolate.run` junto con un parámetro inyectable `runInIsolate = true` (permitiendo omitir la ejecución en isolates separados durante pruebas con `FakeAsync` donde los timers y zones no son compatibles con isolates múltiples).

### Componentes Afectados:
1. `ScoreEditorController.exportStemsAndMidi()`
2. `UniversalMediaIoService.importBytes()`
3. `MediaVaultViewModel._restoreCatalogFromDisk()` & `persistCatalogToDisk()`
