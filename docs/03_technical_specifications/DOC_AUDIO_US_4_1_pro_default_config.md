# Documentación Técnica: AUDIO-US-4.1 Unificación de Configuración Pro de Audio por Defecto

- **ID del Documento:** `DOC-AUDIO-2026-4.1`
- **Título Oficial:** `Unificación de Configuración Pro de Audio por Defecto (48 kHz / 256 frames / Limitador Maestro)`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-08`
- **Última Modificación:** `2026-12-08`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Audio Engineering Team & Tunner Studio Architect`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación detalla la unificación de los parámetros por defecto del motor y matriz de audio en **Tunner** hacia los estándares profesionales (Pro Defaults): frecuencia de muestreo de \(48000\text{ Hz}\), tamaño de búfer de \(256\text{ frames}\) y activación por defecto del limitador maestro de fase cero con umbral de \(-0.3\text{ dBFS}\) y tiempo de liberación de \(50.0\text{ ms}\). Con esto se garantiza consistencia absoluta entre `AudioDeviceMatrixEntity` y `NativeAudioEngineFfi`, eliminando discrepancias previas de \(44.1\text{ kHz}\) / \(512\text{ frames}\) o \(\text{limiter disabled}\).

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Anteriormente, diferentes componentes del sistema inicializaban valores por defecto heterogéneos:
- `AudioDeviceMatrixEntity` inicializaba por defecto a \(44100\text{ Hz}\) y \(512\text{ frames}\).
- `NativeAudioEngineFfi` inicializaba a \(48000\text{ Hz}\) y \(128\text{ frames}\), sin unificación formal de los parámetros del limitador maestro.
Esto generaba reconfiguraciones innecesarias al abrir la consola de estudio y posibles discrepancias en la latencia teórica de búfer.

### 2.2 Fundamento Acústico y Fórmulas
La latencia teórica de búfer se define como:
$$\text{Latencia (ms)} = \frac{\text{bufferSize}}{\text{sampleRate}} \times 1000.0$$
Para los nuevos valores Pro:
$$\text{Latencia} = \frac{256}{48000} \times 1000.0 \approx 5.333\text{ ms}$$
El limitador maestro opera con un umbral \(T = -0.3\text{ dBFS}\):
$$\text{Linear Ceiling} = 10^{\frac{-0.3}{20}} \approx 0.96605$$

---

## 3. Especificación Funcional Detallada

- **REQ-01 (`AudioDeviceMatrixEntity`):** Los valores por defecto de fábrica deben ser `sampleRate = 48000`, `bufferSize = 256`, `masterLimiterEnabled = true`, `masterLimiterThresholdDb = -0.3`, y `masterLimiterReleaseMs = 50.0`.
- **REQ-02 (`NativeAudioEngineFfi`):** Los parámetros de inicialización por defecto deben ser `sampleRate = 48000`, `blockSize = 256`, `masterLimiterEnabled = true`, `masterLimiterThresholdDb = -0.3`, y `masterLimiterReleaseMs = 50.0`.

---

## 4. Diseño Técnico y Arquitectura de la Solución

- **Capa de Dominio (`lib/core/audio/domain/audio_device_matrix_entity.dart`):** Incorporación de campos inmutables para el limitador maestro y actualización de constructores y factorías.
- **Capa de Infraestructura (`lib/features/audio_synthesizer/data/native_audio_engine_ffi.dart`):** Ajuste de `blockSize` a `256` y activación automática del limitador maestro en `_init`.

---

## 5. Criterios de Validación y Pruebas
- Ejecución exitosa de `dart format`, `flutter analyze --no-pub`, y `test/core/audio/`.
