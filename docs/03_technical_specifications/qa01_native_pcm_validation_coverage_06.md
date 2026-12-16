# Especificación técnica: validación del wrapper Native PCM

## Metadatos del Documento
- **ID del Documento:** DOC-QA01-2026-06
- **Título Oficial:** Cobertura de validaciones públicas de Native PCM
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-15
- **Última Modificación:** 2026-12-15
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / Mantenedor Tunner

## 1. Resumen Ejecutivo

La tranche amplía la cobertura de validaciones y retornos seguros del wrapper `NativeAudioEngineFfi` para PCM y streams. El LCOV del CI #1520 registra `native_audio_engine_pcm.dart` en 204/297 líneas (68,69%); se priorizan las ramas que rechazan argumentos fuera de rango o datos vacíos y los métodos de lectura que admiten buffers de capacidad desigual.

Las pruebas usan el engine nativo in-process sin abrir dispositivos físicos. No cambian algoritmos, contratos ni producción.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

La suite ya cubre render, clips, sidechain y resampling funcional; algunas validaciones de índice, regiones inválidas, buffers vacíos y salidas cortas no se ejercitan directamente. Estas ramas son límites públicos del wrapper FFI y deben devolver valores seguros sin invocar hardware.

### 2.2 Fundamento Teórico / Físico / Musical

No se incorporan fórmulas DSP nuevas. La suite valida tamaños de buffers y límites enteros que el wrapper usa antes de transferir datos a memoria nativa.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** Índices de pista fuera de rango y argumentos inválidos producen los códigos de rechazo definidos por la API existente.
- **REQ-02:** Entradas vacías y límites de frames nulos no causan lecturas, escrituras ni asignaciones nativas inválidas.
- **REQ-03:** Buffers de captura incompletos se manejan sin acceder fuera de sus límites.
- **REQ-04:** Las pruebas se ejecutan sin dispositivo físico ni cambios al wrapper.

### 3.2 Casos de Borde y Condiciones de Error
- Engine nativo no disponible.
- Índice negativo o superior al número permitido de tracks.
- Rutas vacías y regiones de loop invertidas/vacías.
- PCM vacío, salida con cero frames o buffers de captura de longitudes distintas.
- Archivo inexistente para decoder o análisis de tempo.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
No se modifica.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
Se invoca el wrapper FFI existente con argumentos límite y archivos inexistentes; las pruebas no requieren permisos de audio del sistema operativo.

### 4.3 Capa de Presentación (Presentation Layer)
No aplica: las pruebas son de infraestructura y contrato público.

## 5. Criterios de Rendimiento y Benchmarking

No se cambia código del callback, asignaciones en tiempo real ni algoritmos. No se requiere benchmark ni medición de latencia.

## 6. Plan de Pruebas y Validación (QA)
- [x] Suite focal: 5 tests aprobados con entradas límite y errores de decoder/stream.
- [x] `flutter analyze --no-pub` limpio; formato y `git diff --check` limpios.
- [x] Unión por línea con CI #1520: `native_audio_engine_pcm.dart` 204/297 → 239/297 (+35). La nueva cobertura combinada queda pendiente del CI completo.

## 7. Referencias Técnicas y Bibliografía
1. `lib/features/audio_synthesizer/data/native_audio_engine_pcm.dart`.
2. `docs/05_implementation_plans/PLAN_QA_01_coverage_90_percent.md`.
