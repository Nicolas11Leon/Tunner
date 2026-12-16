# Plan de Implementación: VAULT-03 Media Vault file-backed

- **ID del Plan:** PLAN-F2-MEDIA-VAULT-2026-01
- **Título de la Implementación:** Importación file-backed y preescucha streaming de audio
- **Fase del Proyecto:** Fase 2
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0316](../04_adrs/0316_media_vault_file_backed_streaming.md)
- **Documento Funcional Base:** [Especificación VAULT-03](../03_technical_specifications/vault03_media_file_backed_streaming.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Persistir audio importado desde una ruta local dentro del workspace y reproducirlo por ruta mediante el decoder nativo de streaming, sin retener permanentemente bytes y PCM completos en el catálogo. Retener metadata y waveform acotada.

### 1.2 Límites del alcance

- **Incluido:** copia acotada por chunks con confinamiento para WAV/FLAC, metadata versionada, waveform incremental, restauración y validación de archivos desaparecidos, preescucha por canal file-backed e importación legacy por bytes para otros formatos.
- **Excluido:** mixdown de duración arbitraria con memoria constante; stems; streaming de red; cambios al decoder nativo DSP-13A.

## 2. Dependencias y tecnologías

- Dart/Flutter y `dart:io` ya usados por el adaptador local; no se agrega paquete ni ABI nativa.
- Reutilizar el ring SPSC de DSP-13A mediante un contrato explícito de canal file-stream; el canal genérico `loadSource` materializa la fuente y no sirve para este flujo.
- El dominio conserva rutas lógicas relativas, nunca rutas host.
- Copia y análisis permanecen asíncronos y con memoria acotada por chunks.

## 3. Plan paso a paso

### Paso 1: Dominio
- [x] Definir metadata opcional `storageRelativePath` y lectura de catálogos legacy.
- [x] Definir puertos de streaming para importar y resolver rutas bajo el workspace.

### Paso 2: Infraestructura
- [x] Copiar el archivo seleccionado por stream a un destino confinado, borrando parciales ante fallo.
- [x] Extraer duración y waveform por ventanas acotadas; conservar importador por bytes para fuentes sin ruta.
- [x] Resolver de forma segura la ruta física y pasarla al canal de audio.

### Paso 3: Presentación
- [x] Preferir ruta file-backed en importación y preescucha; no cargar bytes completos cuando haya path.
- [x] Reportar archivo ausente o ruta inválida; impedir reproducción fuera del workspace.

### Paso 4: QA y limpieza
- [x] Pruebas de ruta, restauración, bytes legacy, missing file, streaming preview y confinamiento.
- [x] Ejecutar analyzer y pruebas dirigidas localmente; corregir los hallazgos observados.
- [ ] Ejecutar gate de 700 LOC y workflows remotos de PR; corregir cualquier fallo.

## 4. Rollback

Revertir el PR. El catálogo mantiene lectura de campos legacy; entradas sin `storageRelativePath` continúan por la ruta previa de bytes/PCM.

## 5. Criterios de aceptación

- Catálogo versionado serializa ruta workspace relativa y metadata sin codificar audio.
- Importación desde ruta usa memoria acotada y no conserva PCM ni bytes completos.
- Preview pasa una ruta local validada a `IStudioFileStreamingAudioChannel`.
- Restore mantiene metadata y tolera archivo ausente sin crashear.
- Fallback de bytes sigue operativo.
- Cada archivo `lib/` afectado <=700 LOC.
- [ ] CI remoto verde.
