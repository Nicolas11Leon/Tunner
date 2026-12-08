# Especificación de Canales de Audio Centrales, Perfiles y Motor Unico

## Metadatos del Documento

- **ID del Documento:** `DOC-AUDIO-CORE-2026-001`
- **Título Oficial:** `Especificacion de Canales de Audio Centrales, Perfiles y Motor Unico en Tunner`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-08`
- **Última Modificación:** `2026-12-08`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Tunner Core Audio Architecture Team`

---

## 1. Resumen Ejecutivo (Executive Summary)

Este documento establece la arquitectura canónica para el subsistema de audio de **Tunner**, consolidando la gestión de canales de audio centralizados (`NativeStudioAudioChannel`), perfiles acústicos profesionales y el motor de decodificación universal en un único flujo determinista sin contención de hilos. Se garantiza un rendimiento con latencia inferior a 10 ms, cero bloqueos en el hilo principal mediante aislamiento en `Isolate` y soporte para rangos acústicos desde $27.5\text{ Hz}$ ($A_0$) hasta $4186\text{ Hz}$ ($C_8$).

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
En arquitecturas de audio previas, la multiplicidad de hilos de captura, la instanciación redundante de motores FFI y la falta de un acoplamiento estrictamente tipado entre la capa de dominio (`lib/domain/audio/`) y la infraestructura de hardware provocaban picos de latencia, fugas de memoria en buffers circulares y discontinuidades en el renderizado de la interfaz visual a 60/120 FPS.

### 2.2 Fundamento Teórico / Físico / Musical
La afinación precisa se rige por el cálculo de desviación en cents respecto a una frecuencia de referencia $f_{\text{ref}}$ (estándar $A_4 = 440\text{ Hz}$):

$$\text{cents} = 1200 \cdot \log_2\left(\frac{f}{f_{\text{ref}}}\right)$$

El procesamiento de señales acústicas opera con frecuencias de muestreo de $44.1\text{ kHz}$ y $48.0\text{ kHz}$, empleando buffers de tamaño potencia de $2$ (típicamente $1024$ o $2048$ muestras) para garantizar la transformada rápida de Fourier (FFT) y algoritmos de estimación de tono (YIN / MPM) sin violar el teorema de Nyquist-Shannon.

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** El sistema debe inicializar un único `NativeStudioAudioChannel` gestionado por `StudioCompositionRoot`, evitando múltiples instancias simultáneas del driver de hardware.
- **REQ-02:** La estimación de tono y los niveles RMS deben procesarse en un `Isolate` dedicado, notificando al hilo de presentación mediante `ValueNotifier` granulares para prevenir re-renderizados globales.
- **REQ-03:** El motor de perfiles acústicos debe permitir alternar dinámicamente entre presets (Vocal, Guitarra, Violín, Piano, Orquesta) ajustando umbrales de `Noise Gate` y ventanas de análisis sin reiniciar el pipeline de audio.

### 3.2 Casos de Borde y Condiciones de Error
- **Silencio y Ruido Ambiental:** Aplicación de un umbral de `Noise Gate` configurable que descarta entradas con amplitud RMS inferior a $-50\text{ dBFS}$.
- **Señales Fuera de Rango:** Manejo seguro de frecuencias inferiores a $20\text{ Hz}$ o superiores a $8000\text{ Hz}$, retornando estados de indefinición en lugar de excepciones fatales.
- **Interrupción de Hardware:** Reconexión automática o reintento de apertura de stream PCM ante desconexión de dispositivos de audio USB o Bluetooth.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
- Entidades puras y Value Objects: `AudioProfile`, `PitchMeasurement`, `AudioChannelConfig`, `AcousticFrequency`.
- Contratos de interfaz independientes de infraestructura (`IStudioMasterDspChain`, `IAudioInputService`).

### 4.2 Capa de Infraestructura / Datos (Data Layer)
- `NativeStudioAudioChannel`: Implementación FFI para interacción con controladores de audio nativos (`native/engine/*.c`).
- Gestión de buffers circulares `Float32List` reutilizables para evitar asignaciones de memoria en el ciclo en tiempo real.
- Decodificación asincrona de archivos WAV/MPEG mediante `Isolate.run`.

### 4.3 Capa de Presentation Layer
- ViewModels reactivos (`TunerViewModel`, `DjConsoleViewModel`) con selectores granulares (`context.select`) y tickers desacoplados a 30/60 Hz.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** $\le 10\text{ ms}$ desde la captura acústica hasta la actualización visual en canvas.
- **Consumo de CPU:** $\le 2\%$ en reposo y procesamiento eficiente en Isolate dedicado durante la captura activa.
- **Consumo de Memoria:** Determinista, sin asignaciones de basura ($GC$-free) en los loops críticos de audio PCM.

---

## 6. Plan de Pruebas y Validación (QA)

- [ ] Pruebas unitarias de dominio para cálculo de cents y conversión de frecuencias ($\ge 90\%$ cobertura).
- [ ] Pruebas de integración con señales de prueba sintéticas (ondas senoidales de 440 Hz, 82.4 Hz, 1046.5 Hz).
- [ ] Pruebas de estrés de 24 horas sin fugas de memoria en buffers de audio.

---

## 7. Referencias Técnicas y Bibliografía

1. *Standard Music Font Layout (SMuFL) - W3C Architecture Guidelines.*
2. *YIN, a fundamental frequency estimator for speech and music - De Cheveigné & Kawahara (2002).*
3. *Dart Native FFI and Isolate Concurrency Documentation.*
