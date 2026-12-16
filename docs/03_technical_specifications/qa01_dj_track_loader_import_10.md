# Especificación técnica: importación local en el selector de pistas DJ

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-10`
- **Título Oficial:** Flujos de importación local del selector de pistas DJ
- **Estado:** `Review`
- **Fecha de Creación:** `2026-12-15`
- **Última Modificación:** `2026-12-15`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

El selector de pistas debe ejecutar los flujos de selección de archivo y de carga por ruta cuando el usuario pulsa los botones correspondientes. La inspección encontró que ambos controles construían callbacks que devolvían la función sin invocarla; por tanto, las acciones visibles no producían efecto.

Esta tranche corrige el despacho y añade pruebas de widget para el selector y sus rutas locales. Conserva el procesamiento de audio existente y no modifica análisis BPM ni síntesis de presets.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El LCOV post-merge de CI #1532 sitúa `dj_track_loader_modal.dart` en 62/133 líneas ejecutadas. Sus pruebas actuales verifican catálogo y carga curada, pero no usan el botón de importación ni el formulario de ruta. En `DjTrackLoaderContent`, los callbacks de “EXAMINAR ARCHIVO” y “CARGAR” retornan la función en vez de ejecutarla.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica un algoritmo musical nuevo. Los bytes de audio siguen decodificándose con `CanonicalWavCodec`; las rutas comprimidas se transcodifican mediante `IAudioTranscoderPort` según la implementación existente.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Pulsar “EXAMINAR ARCHIVO” invoca una vez el selector de plataforma.
- **REQ-02:** Un WAV local con bytes se decodifica y se carga en el deck seleccionado.
- **REQ-03:** Pulsar “CARGAR” con una ruta no vacía carga la pista usando esa ruta y el nombre de archivo como título.
- **REQ-04:** Cancelar el selector o dejar la ruta vacía no carga ni cierra el modal.
- **REQ-05:** La carga correcta cierra el modal y conserva el feedback de éxito existente.

### 3.2 Casos de Borde y Condiciones de Error

- El selector puede devolver `null` (cancelación).
- El archivo puede incluir una ruta con bytes, o bytes embebidos sin ruta.
- La ruta manual se normaliza quitando espacios y aceptando separadores `/` y `\`.
- Una ruta vacía debe finalizar sin delegar carga al view model.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se mantienen `IPlatformFileGateway` y `IAudioTranscoderPort`; no se añaden contratos ni entidades.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Las pruebas usan un gateway en memoria y WAV PCM sintético codificado con `CanonicalWavCodec`; no acceden al sistema de archivos ni a hardware.

### 4.3 Capa de Presentación (Presentation Layer)

Se corrige el enlace de `onPressed` en los dos botones de importación y se prueba el flujo mediante `DjTrackLoaderModal`.

## 5. Criterios de Rendimiento y Benchmarking

No se cambia el procesamiento ni el tiempo real de audio. La importación sigue siendo asíncrona y ejecutada tras una acción explícita del usuario.

## 6. Plan de Pruebas y Validación (QA)

- [x] La acción de examinar invoca el gateway y carga bytes WAV en el deck.
- [x] La carga por ruta invoca al view model y conserva título y ruta.
- [x] Ruta vacía mantiene el modal abierto sin mutar el deck.
- [x] Suite focal 8/8; regresiones 5/5; análisis completo limpio.
- [x] Cancelación del selector conserva el modal abierto sin mutar el deck.
- [x] Formato y `git diff --check` pasan.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/dj_console/presentation/dj_track_loader_modal.dart`
2. `lib/features/dj_console/presentation/dj_track_loader_content.dart`
3. `lib/core/audio/domain/canonical_wav_codec.dart`
4. LCOV del artefacto post-merge CI #1532.

El artefacto CI #1533 para esta tranche reporta `core/` + `features/` en 73.584/82.886 (88,7774%); el modal llega a 104/133 líneas y el contenido a 244/248.
