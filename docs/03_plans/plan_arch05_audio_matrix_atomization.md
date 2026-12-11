# Plan de Implementación: ARCH-05 Atomización de la matriz de audio (#630)

## Metadatos del Plan

- **ID del Plan:** `PLAN-ARCH-05-AUDIO-MATRIX-2026-630`
- **Título de la Implementación:** `Extracción de colaboradores puros para presets y sincronización FFI de la matriz de audio`
- **Fase del Proyecto:** `Fase 8 — Hardening estructural`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR-ARCH-05-630](../04_adrs/arch05_audio_matrix_collaborators.md)
- **Documento Funcional Base:** [DOC-ARCH-05-630](../03_technical_specifications/arch05_audio_matrix_atomization.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Reducir `studio_audio_device_matrix_service.dart` a un máximo de 700 LOC mediante la extracción cohesiva de operaciones de preset/calibración y sincronización de controles FFI. Se conserva sin cambios de contrato la API de la fachada y el comportamiento de audio en tiempo real.

### 1.2 Límites del Alcance
- **Incluido:** colaboradores Dart puros bajo `lib/core/audio/infrastructure/`, pruebas unitarias directas de ambos y regresiones de la matriz.
- **Excluido:** cambios a DSP, hardware, latencia, callbacks de captura/vúmetro, firmas públicas, dependencias o comportamiento funcional.

## 2. Análisis de Dependencias y Tecnologías
- SDK y dependencias: los ya fijados en `pubspec.yaml`; sin nuevos paquetes.
- Riesgo tecnológico: refactor estructural de riesgo medio. No se agrega FFI; el colaborador de sincronización recibe el puerto existente y se invoca sincrónicamente en los mismos puntos.
- Impacto en el bucle de audio: ninguno; el procesamiento por muestra queda intacto.

## 3. Plan Paso a Paso de Ejecución
1. Extraer la composición de estado preset/calibración en una función pura y probar campos y valores derivados.
2. Extraer sincronización nativa de master, EQ y compresor a un colaborador síncrono puro respecto a estado, manteniendo las llamadas al puerto existentes.
3. Delegar desde la fachada; no mover ni envolver callbacks de audio RT.
4. Formatear los archivos afectados y ejecutar pruebas objetivo, regresión y análisis estático.

## 4. Estrategia de Rollback
- **Punto de Restauración Git:** HEAD de la rama al iniciar el issue.
- **Mitigación Inmediata:** revertir el commit de atomización; las extracciones no cambian contratos persistidos ni formatos.

## 5. Criterios de Aceptación
- [ ] Fachada y colaboradores con <=700 LOC cada uno.
- [ ] API pública, orden/condiciones de llamadas nativas y ruta de audio RT preservados.
- [ ] Pruebas unitarias de colaboradores y regresiones de presets/FFI en verde.
- [ ] `flutter analyze --no-pub` limpio.
- [ ] Documentación y ADR registrados.
