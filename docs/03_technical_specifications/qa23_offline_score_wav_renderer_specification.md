# Especificación técnica QA-23: renderer WAV de partituras

## Metadatos del Documento

- **ID del Documento:** DOC-AUDIO-2026-23
- **Título Oficial:** Modularización del renderer WAV offline
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-12
- **Última Modificación:** 2026-12-12
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Tunner Maintainers

## 1. Resumen Ejecutivo

`OfflineScoreWavRenderer` reúne extracción temporal de eventos, render mono/estéreo, adaptadores SoundFont y codificación WAV en un archivo superior al límite de tamaño del proyecto. Esta entrega separa responsabilidades en partes de la misma biblioteca para reducir el tamaño de cada fuente y conservar API, aislamiento de sesiones y resultados PCM.

La salida WAV, MIDI, la planificación de notas, los motores de síntesis y el orden de eventos no cambian. El refactor documenta las duraciones mínimas de eventos y grace notes y el tamaño de bloque que ya utiliza el motor.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El renderer mide 1227 LOC y mezcla conversión de ticks a segundos, renderizado por bloques, rutas de SF2/voice pool/fallback, mezclas estéreo y salida WAV. Esa concentración incumple el límite de LOC y hace más difícil mantener pruebas dirigidas por responsabilidad.

### 2.2 Fundamento Teórico / Físico / Musical

Los tiempos de evento se calculan con el mapa musical: `t = ticksToMs(tick, tempoMap) / 1000`. Los buffers se dimensionan como `round(t * sampleRate)`. El renderer por sesión procesa como máximo 1024 frames por llamada; ese tamaño limita el buffer temporal reutilizado, no altera posiciones de eventos ni la cuantización temporal. Los eventos ordinarios tienen piso de 20 ms para evitar duraciones nulas por redondeo; las grace notes duran 50 ms en la representación existente. Estas reglas se documentan en segundos y frames, con sus valores conservados.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Mantener los nombres, firmas, tipos de retorno, valores por defecto y constructor públicos de `OfflineScoreWavRenderer`.
- **REQ-02:** Separar extracción/temporización, render de eventos, sesiones/buffers estéreo y codificación WAV en partes de biblioteca.
- **REQ-03:** Conservar algoritmo, orden de eventos, política de redondeo, perfil de síntesis, pan, dither y cuantización.
- **REQ-04:** Documentar bloque de 1024 frames, piso de 20 ms para eventos y 50 ms para grace notes, manteniendo escala PCM y header en el codec canónico.
- **REQ-05:** Preservar WAV/MIDI y muestras PCM mediante regresiones.

### 3.2 Casos de Borde y Condiciones de Error

- Partituras vacías conservan duración mínima previa y buffers vacíos donde corresponda.
- Eventos fuera del buffer o con duración nula siguen ignorándose/clampándose según la ruta original.
- Las sesiones offline se liberan en `finally`, incluso si el render falla.
- SF2, pool polifónico y fallback aditivo mantienen el mismo orden de precedencia.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

La clase fachada conserva entidades y API. Las operaciones se distribuyen en partes `part of` de la misma biblioteca, sin dependencias ni cambios en contratos públicos. Se mantiene acceso a los símbolos privados y al oscilador inyectado.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

No se añaden dependencias ni acceso a hardware. `CanonicalWavCodec` continúa siendo el dueño de headers, escalado y cuantización WAV.

### 4.3 Capa de Presentación (Presentation Layer)

Sin cambios de presentación.

## 5. Criterios de Rendimiento y Benchmarking

- Render de sesión conserva bloques de hasta 1024 frames y buffers de trabajo reutilizados.
- Sin loops de espera activa ni asignaciones por frame añadidas.
- Se conserva el coste y patrón de llamadas del render previo.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Pruebas existentes de render mono, estéreo, SF2, fallback y WAV.
- [x] Regresión PCM con muestra y pico de referencia; WAV con header RIFF/WAVE, longitud, sample rate, frames y muestra decodificada ligada al PCM.
- [ ] Análisis, formato, límite de LOC e integración CI.

## 7. Referencias Técnicas y Bibliografía

1. `CanonicalWavCodec` del propio repositorio: formato, header, escalado y cuantización PCM.
2. `TempoMap` del dominio: conversión de ticks musicales a tiempo.
