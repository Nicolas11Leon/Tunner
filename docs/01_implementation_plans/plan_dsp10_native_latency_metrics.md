# Plan de Implementación: DSP-10 Métricas nativas del periodo de búfer

- **ID del Plan:** PLAN-F2-DSP10-2026-001
- **Título de la Implementación:** Informar el periodo de callback configurado y el reportado por miniaudio
- **Fase del Proyecto:** Fase 2
- **Estado:** Aprobado / En Progreso
- **ADR Relacionado:** [ADR-0318](../04_adrs/0318_dsp10_native_latency_metrics.md)
- **Documento Funcional Base:** [Especificación DSP-10](../03_technical_specifications/dsp10_native_latency_metrics.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Hacer que la barra inferior y la consola maestra presenten datos del motor C11 acerca de la configuración de callback y, cuando miniaudio los publique, del periodo interno de reproducción. El valor temporal se denomina **periodo estimado de búfer**. No representa latencia acústica ni round-trip medida.

### 1.2 Límites

- **Incluido:** snapshot acotado de configuración C11 y playback; periodo playback estimado; DTO de dominio; integración FFI/servicio; visualización con fuente y disponibilidad explícitas; pruebas de fórmula y casos sin dispositivo.
- **Excluido:** medición física loopback, latencia de DAC/ADC, estimación de colas del sistema operativo, compensación de latencia y sondeo periódico del callback.

## 2. Dependencias y tecnologías

- Reutilizar el motor C11, la ABI FFI existente y `ma_device` del miniaudio ya vendorizado.
- El periodo reportado por miniaudio es una observación del backend, no una medida de latencia acústica. La aplicación calculará `ms = 1000 * frames / sampleRate` usando frames y tasa de una misma fuente.
- Publicar el snapshot con campos atómicos y una secuencia de publicación; el lector hace un intento acotado y puede devolver “no disponible”. No se bloquea ni se añade trabajo al callback de audio.
- Sin dependencias nuevas.

## 3. Plan paso a paso

### Paso 1: Contrato y documentación
- [x] Distinguir periodo configurado, periodo interno informado y latencia física no disponible.
- [x] Documentar procedencia, unidades, fórmula y limitaciones del estimador.
- [x] Registrar la decisión de no denominar el periodo “latencia real”.

### Paso 2: Datos e infraestructura
- [ ] Añadir un snapshot C11 consistente con tasa/tamaño configurados y periodo/tasa de playback publicados por miniaudio.
- [ ] Capturar y retirar los datos del dispositivo en su ciclo de vida sin consultar estructuras de miniaudio desde Dart.
- [ ] Exponer un DTO puro por el puerto de audio y mantener una lectura de intento único.
- [ ] Respetar el límite de 700 LOC por fuente modificada.

### Paso 3: Presentación y QA
- [ ] Reemplazar el texto “latencia” ambiguo en la barra de estado por periodo estimado y procedencia.
- [ ] Añadir el mismo dato a la consola maestra, incluyendo el estado “no disponible”.
- [ ] Probar frames/tasa, fuente, dispositivo desconectado y datos incompletos; ejecutar arquitectura, analyzer y regresiones.

### Paso 4: Integración
- [ ] Corregir cada fallo de CI y verificar CI completa.
- [ ] Abrir y fusionar PR exclusiva a `qa`; cerrar #656 con la evidencia integrada.

## 4. Rollback

Revertir la PR. La telemetría es de solo lectura y no altera el audio; la presentación puede volver a mostrar la configuración previamente existente.

## 5. Criterios de aceptación

- [ ] El C11 comunica la configuración solicitada del motor y, cuando está activa y disponible, la tasa y el periodo playback publicados por miniaudio.
- [ ] El estimado de periodo usa `1000 * frames / sampleRate` de la misma fuente.
- [ ] La UI nombra explícitamente “periodo estimado de búfer” y distingue dato backend, configuración y ausencia de dato.
- [ ] No se infiere ni se etiqueta como latencia round-trip/hardware.
- [ ] La lectura no usa locks ni espera y el callback no recibe trabajo adicional.
- [ ] Tests, analyzer, gate LOC, arquitectura/Tarjan y CI completa pasan.
