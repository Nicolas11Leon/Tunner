# Especificación técnica: cobertura de carga FFI del motor nativo

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-31`
- **Título Oficial:** Validación de carga y fallback de NativeAudioEngineFfi
- **Estado:** `Validado por CI`
- **Fecha de Creación:** `2026-12-16`
- **Última Modificación:** `2026-12-16`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

Esta tranche amplía las pruebas del wrapper FFI de `NativeAudioEngineFfi` verificando la misma biblioteca nativa que compila el hook del proyecto cuando se abre mediante una ruta explícita. También valida el estado seguro cuando la carga por ruta falla y el motor usa su fallback.

El alcance se limita al testeo del enlace dinámico real y a los getters/rutas de degradación públicas. No se modifica la ABI, el motor C ni la selección de dispositivos físicos.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El LCOV post-merge CI #1541 reporta `native_audio_engine_bindings.dart` en 154/226 líneas; 72 líneas continúan sin ejecutar. La ruta de carga normal usa Native Assets, así que el bloque alternativo que abre la biblioteca desde un path explícito permanece sin prueba directa aunque el archivo `.so`, `.dylib` o `.dll` real ya sea generado por el hook.

### 2.2 Fundamento Teórico / Físico / Musical

No se alteran fórmulas DSP, buffers PCM, latencia ni formatos de audio. La prueba utiliza la biblioteca compilada por el hook y el contrato FFI que ya consume el wrapper.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** El test obtiene del manifiesto de Native Assets la ruta absoluta a la biblioteca real del motor para la plataforma anfitriona.
- **REQ-02:** `NativeAudioEngineFfi` se inicializa desde esa ruta, conserva la ruta y publica un puntero nativo válido.
- **REQ-03:** Los getters y la lista de dispositivos devuelven valores consistentes cuando la instancia está disponible.
- **REQ-04:** Una ruta inválida degrada a estado no disponible, getters seguros y dispositivos predeterminados sin lanzar excepciones.
- **REQ-05:** El dispose libera la instancia y puede repetirse sin duplicar destrucción.

### 3.2 Casos de Borde y Condiciones de Error

- El manifiesto puede no contener una entrada del motor para la plataforma activa: el test falla con diagnóstico explícito en lugar de saltarse la validación.
- La ruta explícita debe existir y ser absoluta antes de invocar FFI.
- El fallback no debe acceder a punteros nulos ni a callbacks nativos no inicializados.
- La enumeración de dispositivos se valida sin exigir la presencia de hardware físico.
- La lectura de loop consulta el estado nativo directamente; la orden pública de loop se encola y no se usa como precondición para esperar un cambio sin render activo.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

No se modifica el dominio ni la interfaz `INativeAudioEnginePort`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

El test lee `build/native_assets/<platform>/native_assets.json`, extrae la entrada real de `native_audio_engine_ffi.dart` y carga ese binario a través del constructor público existente. La carga no inicia streams ni toma control de dispositivos.

### 4.3 Capa de Presentación (Presentation Layer)

No aplica; el wrapper se valida directamente con `flutter_test`.

## 5. Criterios de Rendimiento y Benchmarking

No se cambia el código de producción ni se agregan esperas activas. La prueba invoca funciones de creación, consulta y destrucción sin iniciar reproducción continua.

## 6. Plan de Pruebas y Validación (QA)

- [x] Validar la carga explícita desde la biblioteca real generada por el hook Linux.
- [x] Validar punteros, getters y cierre/destrucción de la instancia.
- [x] Validar ruta inválida, estado fallback y dispositivos por defecto sin hardware.
- [x] Ejecutar pruebas focales (15/15), análisis estático y formato. LCOV local subió de 154/226 a 219/226 (+65); quedan 7 líneas en ramas de fallo de creación y enumeración.
- [x] CI #1542 aprobó los cuatro shards, análisis, builds de plataforma, Xvfb, MCP AOT, DSP-05 Linux/macOS y los compiladores nativos. LCOV oficial del PR: 219/226 (96,90%) para el binding; `core/` + `features/` 73.736/82.886 (88,9607%), +63 líneas frente a la base #1541; faltan 862 líneas para 90%.
- [ ] Confirmar la cobertura LCOV post-merge.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/audio_synthesizer/data/native_audio_engine_bindings.dart`
2. `lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart`
3. `hook/build.dart`
4. `build/native_assets/<platform>/native_assets.json`
5. LCOV oficial post-merge CI #1541.
