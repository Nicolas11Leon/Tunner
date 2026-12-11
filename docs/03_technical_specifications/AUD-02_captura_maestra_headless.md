# Captura maestra y composición headless

- **ID del Documento:** DOC-AUDIO-2026-AUD02
- **Título Oficial:** Veracidad de captura maestra en MCP headless
- **Estado:** Review
- **Fecha de Creación:** 2026-12-10
- **Última Modificación:** 2026-12-10
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Equipo Tunner

## 1. Resumen Ejecutivo

La matriz debe conservar el servicio de captura que recibe por inyección. El servidor MCP headless detecta el servicio en memoria y rechaza la captura inexistente, sin anunciar una ruta de salida.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

La matriz reemplazaba cualquier implementación inyectada que no fuera el servicio de archivo concreto. Esto eludía la comprobación MCP de captura en memoria y creaba un WAV sin fuente real de audio.

### 2.2 Fundamento Teórico / Físico / Musical

El bus maestro es una señal digital estéreo; un archivo WAV vacío no demuestra que exista una fuente o captura de señal. Este cambio no modifica el procesamiento acústico.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** La matriz usa la implementación inyectada y, si no existe, crea la implementación de archivo habitual.
- **REQ-02:** MCP headless rechaza start y stop con el servicio en memoria sin publicar archivo ni estado de grabación.
- **REQ-03:** La implementación de archivo conserva el tap nativo y permite finalizar el WAV de las muestras recibidas.

### 3.2 Casos de Borde y Condiciones de Error

Los errores de apertura de archivo se propagan; no se declara la matriz grabando cuando falla el inicio. El silencio es señal válida y no constituye prueba de ausencia de dispositivo.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Se conserva el contrato `IStudioMasterCaptureService`, sin cambios.

### 4.2 Capa de Infraestructura / Datos

La matriz almacena el contrato inyectado. La implementación de archivo recibe el tap nativo de la matriz cuando existe; si no existe, conserva el tap propio inyectado. Si no hay inyección se conserva el servicio de archivo por defecto.

### 4.3 Capa de Presentación

Sin cambios. MCP mantiene su comprobación existente antes de iniciar captura.

## 5. Criterios de Rendimiento y Benchmarking

No se introducen temporizadores, bucles, copias de audio ni dependencias. No se afirma una mejora o medición de latencia, CPU o memoria.

## 6. Plan de Pruebas y Validación (QA)

- [x] Prueba MCP headless de inicio y parada sin archivo.
- [x] Prueba de identidad del servicio inyectado y del flujo de muestras.
- [x] Prueba existente de WAV real y tap nativo.
- [x] Pruebas enfocadas: 16 pruebas aprobadas; análisis estático de archivos modificados.
- [ ] Validación con dispositivo físico y WAV reproducible en un entorno con hardware (no sustituida por pruebas sintéticas).

## 7. Referencias Técnicas y Bibliografía

1. Contrato `lib/core/audio/domain/i_studio_master_capture_service.dart`.
2. Servicio `lib/core/audio/infrastructure/studio_master_capture_service.dart`.
3. Composición `lib/app/headless_composition_root.dart`.
