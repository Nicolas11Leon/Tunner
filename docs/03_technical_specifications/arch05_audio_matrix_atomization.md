# DOC-ARCH-05-630: Atomización del servicio de matriz de audio

## Metadatos del Documento

- **ID del Documento:** `DOC-ARCH-05-2026-630`
- **Título Oficial:** `Colaboradores de presets y sincronización nativa para la matriz de audio`
- **Estado:** `Review`
- **Fecha de Creación:** `2026-12-11`
- **Última Modificación:** `2026-12-11`
- **Fase Asociada:** `Fase 8`
- **Autor / Revisor Principal:** `Equipo Tunner`

## 1. Resumen Ejecutivo
La matriz de dispositivos agrupa orquestación de hardware, estado de presets y sincronización de DSP nativo en una misma fachada. Esta especificación define la separación de las operaciones de preset/calibración y de sincronización de parámetros FFI en colaboradores pequeños, manteniendo intacto el contrato público y el procesamiento de muestras.

La intervención reduce el tamaño del servicio por debajo de 700 LOC. Las llamadas a audio nativo permanecen síncronas en los mismos puntos de la secuencia de operaciones y no se introducen asignaciones ni lógica nueva dentro del callback de audio.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
`StudioAudioDeviceMatrixService` supera el umbral de 700 LOC y combina varias responsabilidades. Presets/calibración mantienen una transacción con rollback; la sincronización nativa traduce estado de matriz a controles del motor. Su extracción reduce acoplamiento cognitivo sin introducir otra capa de asincronía en el audio.

### 2.2 Fundamento Teórico / Físico / Musical
No se modifican fórmulas DSP, unidades, frecuencias de muestreo ni representación de ganancia. La conversión existente de dB a ganancia lineal sigue centralizada en `StudioMasterAudioMixer`.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** La fachada mantiene las mismas firmas, getters y semántica observable.
- **REQ-02:** El colaborador de presets compone una matriz con los valores del preset, preservando los campos no incluidos según `copyWith` y la política actual de rollback.
- **REQ-03:** El colaborador FFI envía ganancia, mute, EQ, bypass, compresión y mono en idéntico orden/condición a como se hacía antes.
- **REQ-04:** El callback `processMasterStereoSamples` no delega a colaboradores nuevos y mantiene el procesamiento por muestra sin cambios.

### 3.2 Casos de Borde y Condiciones de Error
- Puerto nativo ausente o no disponible: no se realizan llamadas, igual que antes.
- Error durante la aplicación del preset: se restaura la matriz previa, DSP y salida conforme al rollback existente, se registra y se relanza.
- Captura, medición RMS/peak, rate limit de emisión y buffers scratch: fuera del cambio.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio
No se introducen entidades ni dependencias nuevas de dominio.

### 4.2 Capa de Infraestructura / Datos
Dos colaboradores Dart síncronos en infraestructura: uno transforma estado/preset de forma determinista; el otro traduce matriz a los métodos del puerto nativo. La fachada sigue controlando persistencia, notificación, orden de operaciones y ciclo de vida.

### 4.3 Capa de Presentación
Sin cambios; la fachada pública sigue siendo inyectada por `IStudioAudioDeviceMatrixService`.

## 5. Criterios de Rendimiento y Benchmarking
La ruta por muestra se deja intacta y no se añaden objetos temporales en ella. La sincronización FFI es configuración de control, no callback por muestra. No se reclama una mejora de latencia; la métrica de aceptación es LOC <=700 por archivo.

## 6. Plan de Pruebas y Validación (QA)
- [ ] Pruebas de composición preset: campos, valores y campos preservados.
- [ ] Pruebas de sincronización FFI: estado disponible/no disponible y valores traducidos.
- [ ] Regresión de aplicación/rollback de presets y wiring nativo.
- [ ] Análisis estático y comprobación LOC de todos los archivos modificados.

## 7. Referencias Técnicas y Bibliografía
1. `docs/04_adrs/0269_god_classes_atomization_arch10.md` — límite de atomización de 700 LOC.
2. `lib/core/audio/domain/i_native_audio_engine_port.dart` — contrato del motor nativo.
3. `lib/core/audio/domain/studio_master_audio_mixer.dart` — conversión de ganancia existente.
