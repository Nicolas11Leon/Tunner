# Especificación UX-07: Eficiencia de painters de la consola DJ

## Metadatos

- **ID del Documento:** `DOC-UX-2026-792`
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Mantenedor Tunner

## 1. Resumen Ejecutivo

Los painters DJ se reconstruyen con estado de controles y telemetría. El painter de hardware solicita repaint incondicional mientras usa una función que lee estado mutable, y los tres painters vuelven a crear y maquetar textos durante `paint()`. El resultado es trabajo redundante de renderizado y layouts temporales por frame.

Esta especificación conserva el comportamiento interactivo y los píxeles visibles, compara snapshots inmutables de entradas, retiene layouts tipográficos en un cache LRU acotado y separa el repintado de dos canvas que aún comparten capa con widgets que cambian con otra frecuencia.

## 2. Contexto y Justificación

### 2.1 Estado actual

- `DjHardwareConsolePainter.shouldRepaint` retorna `true` siempre que se proporciona `getControlValue`.
- La consola pasa un closure ligado a estado mutable del ViewModel; no ofrece al painter un valor anterior contra el que comparar.
- `DjHardwareConsolePainter`, `DjParallelWaveformPainter` y `_JogWheelPainter` crean `TextPainter` y llaman `layout()` dentro de `paint()`.
- De seis call sites identificados, hardware, jog, docking y modo modular ya tienen `RepaintBoundary`; los modos pro y split no.

### 2.2 Fundamento técnico

`TextPainter.layout()` prepara un párrafo tipográfico reutilizable si texto, estilo, dirección y restricciones no cambian. Las entradas del cache se liberan con `TextPainter.dispose()` al desalojarlas y al destruir el estado propietario. Con capacidad `C=64`, la cantidad de recursos de layout retenidos por canvas queda acotada por `C`; el LRU elimina primero la entrada menos reciente.

`CustomPainter.shouldRepaint` compara el delegate nuevo con el anterior; puede retornar `false` si sus entradas visuales no cambian. Una `RepaintBoundary` genera una display list independiente útil cuando el subtree y su entorno se repintan con frecuencias distintas. No se usará como adorno ni se anidará en las ubicaciones ya aisladas.

## 3. Especificación Funcional

### 3.1 Requerimientos

- **REQ-01:** el snapshot de controles contiene valores para cada zona relevante en el momento de construir el delegate y no cambia durante `paint()`.
- **REQ-02:** `shouldRepaint` retorna `false` cuando todas las entradas de dibujo son equivalentes y `true` ante cualquier cambio que altere píxeles.
- **REQ-03:** layouts de texto equivalentes se reutilizan dentro de la vida del widget; cada clave incluye texto, `TextStyle` y `TextDirection`.
- **REQ-04:** el cache LRU retiene como máximo 64 entradas; eviction y disposal liberan cada `TextPainter` exactamente una vez.
- **REQ-05:** el cache es propiedad de un `State` de UI y todos sus accesos suceden en el isolate UI; no se comparte entre isolates.
- **REQ-06:** los call sites pro y split separan el repaint del canvas DJ. Sitios que ya tienen boundary no reciben otra capa.
- **REQ-07:** apariencia, hit testing, gestures, frecuencia de telemetría y audio permanecen iguales.

### 3.2 Casos de borde y errores

- Texto distinto, cambio de color/fuente/peso/dirección crea una entrada nueva.
- Al alcanzar 64 claves, se elimina y dispone la entrada LRU antes de insertar.
- Desmontar el widget dispone todas las entradas restantes y el cache no se reutiliza.
- Snapshot vacío mantiene el aspecto de hardware sin indicadores de control.
- El resize por sí mismo puede pintar, según las reglas de Flutter; `shouldRepaint` no sustituye el manejo de tamaño.

## 4. Diseño Técnico y Arquitectura

### 4.1 Dominio

Sin cambios; no se añaden conceptos de dominio.

### 4.2 Datos / Infraestructura

Sin cambios; no se toca hardware, streams de audio ni persistencia.

### 4.3 Presentación

`DjCachedCustomPaint` crea un `DjTextLayoutCache` por `State`, construye el painter con esa referencia y libera el cache en `dispose`. El cache usa `LinkedHashMap` con política LRU y capacidad fija de 64. Los tres painters reutilizan `TextPainter` del cache para dibujar etiquetas.

`DjVisualMappingOverlay` toma un snapshot inmutable de valores de controles al construir el delegate. `shouldRepaint` compara el snapshot, tokens, skin, zona seleccionada, keymap, badges y rotación. Waveform compara todos los datos visibles de ambos decks y referencias de waveform; jog wheel compara etiqueta, tokens, color, estado y ángulo.

Se añaden boundaries a pro panel y split waveform. Los call sites de hardware, jog, docking y modular conservan sus boundaries actuales.

## 5. Rendimiento y Benchmarking

- Retención de layouts: ≤64 entradas por canvas.
- Eviction y liberación: O(1) amortizado en `LinkedHashMap`.
- No se hace I/O, sincronización, asignación de recursos nativos ni trabajo DSP dentro del callback de audio.
- Verificación visual con capturas golden/pintura de prueba; revisión del timeline con `debugProfilePaintsEnabled` o DevTools, comparando layouts y repaints en estado estable y durante telemetría.

## 6. QA

- Pruebas unitarias del LRU: hit, orden de uso, límite, eviction y disposal.
- Pruebas de `shouldRepaint` para igualdad y cambios de cada entrada visual.
- Prueba widget de interacción de hardware y actualización de telemetría.
- Suite DJ existente, `flutter analyze --no-pub`, SCC/LOC y CI.

## 7. Referencias

1. [Flutter `TextPainter`](https://api.flutter.dev/flutter/painting/TextPainter-class.html)
2. [Flutter `CustomPainter.shouldRepaint`](https://api.flutter.dev/flutter/rendering/CustomPainter/shouldRepaint.html)
3. [Flutter `RepaintBoundary`](https://api.flutter.dev/flutter/widgets/RepaintBoundary-class.html)
