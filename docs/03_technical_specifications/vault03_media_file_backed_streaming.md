# DOC-MEDIA-2026-01: VAULT-03 Media Vault file-backed

- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner

## 1. Resumen ejecutivo

Los archivos largos importados desde disco se almacenan en el workspace del usuario y el catálogo conserva solo sus metadatos, una ruta lógica relativa y un resumen de forma de onda acotado. La preescucha usa el decoder nativo por archivo de DSP-13A.

La importación por bytes sigue disponible para activos embebidos o gateways sin ruta. La importación desde ruta copia en segundo plano con memoria temporal acotada por el tamaño de chunk, no por la duración del audio.

## 2. Contexto y justificación

### 2.1 Problema

El importador actual decodifica el WAV completo, mantiene bytes originales y PCM Float32 y genera la forma de onda desde las muestras completas. El catálogo serializa metadata, pero el preview reconstruye un WAV en memoria.

### 2.2 Fundamento

La forma de onda de vista general se calcula por ventanas de `W` frames. Para cada bloque `x[i]`, se conserva `p[j] = max(abs(x[i]))` de su ventana. La cantidad de picos se limita a `P` por archivo; la memoria temporal de audio queda acotada a la ventana del decoder más el chunk de copia, independientes de la duración. La duración se calcula desde frames y frecuencia: `t = frames / sampleRate`.

## 3. Especificación funcional

- **REQ-01:** Para WAV y FLAC locales con ruta, copiar el original a `media_vault/assets/<id>.<ext>`. Otros formatos conservan el importador por bytes hasta que el decoder streaming nativo tenga cobertura validada.
- **REQ-02:** El catálogo almacena versión, metadata, picos y solo una ruta workspace relativa; nunca una ruta absoluta del host.
- **REQ-03:** La restauración reconstruye metadata y conserva el path lógico; ausencia del archivo invalida solo la reproducción.
- **REQ-04:** Preview valida/resuelve la ruta dentro del workspace y llama `IStudioFileStreamingAudioChannel.loadFileStreamSource`; el canal usa DSP-13A y no carga bytes completos. Stop, pausa, seek y dispose liberan o controlan el worker nativo.
- **REQ-05:** Sin ruta, importación por bytes conserva el comportamiento anterior.
- **REQ-06:** La forma de onda se obtiene progresivamente en ventanas y mantiene un máximo configurado de picos.
- **REQ-07:** Mixdown arbitrario queda fuera de alcance; un activo file-backed sin buffer no debe producir materialización implícita no acotada.

### 3.1 Casos de borde y errores

Ruta absoluta fuera del workspace, traversal, symlink escapando raíz, archivo eliminado, stream interrumpido, extensión comprimida no soportada, archivo vacío, conflicto de id y registro legacy sin path deben retornar error controlado o elegir fallback explícito; deben eliminarse archivos parciales.

## 4. Arquitectura

- **Dominio:** `MediaAssetEntity.storageRelativePath`; JSON versionado mantiene campos actuales y acepta entradas legacy.
- **Datos:** capacidad para importar/copiar por stream al repositorio confinado y resolver path lógico para reproducción. El adaptador local valida origen y destino, escribe a temporal y renombra al finalizar. El gateway expone stream de lectura de la selección local.
- **Presentación:** `MediaVaultViewModel` prefiere path sobre bytes/PCM y usa canal identificado de `IStudioAudioEngine` que implementa la capacidad file-stream. El canal genérico `loadSource(filePath:)` lee el archivo completo y queda excluido de este camino. No se acopla widgets a plugins.
- **Decodificación/análisis:** reutilizar fuente file-backed DSP-13A; extraer resumen progresivo sin retener el stream entero.

## 5. Rendimiento

La memoria temporal debe ser `O(chunkBytes + windowFrames + maxPeaks)` y no crecer con segundos importados. La copia y decodificación no bloquean el hilo UI ni el callback de audio. El stream nativo conserva sus buffers acotados DSP-13A.

## 6. QA

- [x] Unitarias: serialización versionada y legacy; import path y fallback bytes; límites de waveform.
- [x] Integración: restaurar y preescuchar; archivos faltantes y rutas maliciosas; copia interrumpida sin residuos.
- [x] Analyzer y suites afectadas localmente.
- [ ] Gate LOC y workflows completos de PR.

## 7. Referencias

- Issue #904: https://github.com/Nicolas11Leon/Tunner/issues/904
- DSP-13A #903 y PR de integración.
- [ADR-0316](../04_adrs/0316_media_vault_file_backed_streaming.md).
