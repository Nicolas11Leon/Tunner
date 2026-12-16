# Plan de implementación: cobertura de validaciones Native PCM

## Metadatos del Plan
- **ID del Plan:** PLAN-QA01-NATIVE-PCM-2026-06
- **Título de la Implementación:** Pruebas de límites para el wrapper FFI Native PCM
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no se modifica arquitectura ni dependencias
- **Documento Funcional Base:** [Especificación Native PCM](../03_technical_specifications/qa01_native_pcm_validation_coverage_06.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Aumentar la cobertura de `native_audio_engine_pcm.dart` mediante entradas límite y rutas de error del API existente, manteniendo intacta la producción y el objetivo combinado de 90% de #810.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido:** pruebas directas de validación del wrapper, rutas de buffer y fallos controlados.
- **Excluido:** cambios de C/Dart de producción, cambios DSP, dependencias, API pública, ADR o pruebas con hardware.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart y librerías fijadas por el lockfile; no se añade paquete.
- **Riesgo Tecnológico:** usa FFI ya existente y el motor nativo compilado por el proyecto; no agrega dependencias ni modifica el callback de audio.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Inspección del gap
- [x] Medir LCOV de CI #1520: `native_audio_engine_pcm.dart` 204/297 (68,69%); cobertura combinada 73.387/82.884 (88,5418%).
- [x] Revisar las suites de audio existentes para evitar duplicar rutas funcionales y centrar el tranche en precondiciones y límites.

### Paso 2: Pruebas de infraestructura
- [x] Añadir pruebas focales sin dispositivo físico para índices, rutas, regiones, buffers límite y fallos de decoder.
- [x] Mantener el cambio exclusivamente en pruebas y documentación.

### Paso 3: Pruebas, verificación y limpieza
- [x] Suite focal: 5 tests aprobados; `flutter analyze --no-pub` limpio.
- [x] Formato y `git diff --check` limpios; la suite nueva tiene menos de 120 LOC.
- [x] LCOV focal unido con CI #1520: 204/297 → 239/297 (+35); el porcentaje combinado se actualizará tras el CI completo.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `dbd7e7825f58a34ab4b7598aef2811136686b1cb` (qa, PR #1023).
- **Mitigación Inmediata:** revertir únicamente el commit de pruebas/documentación si revela un comportamiento inestable del engine.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Código adherido a `AGENTS.md`.
- [ ] Sin cambios de producción, DSP ni busy-wait.
- [ ] Suite focal aprobada y analyzer limpio.
- [ ] Documentación actualizada con LCOV y CI.
- [ ] Integrar en `qa` solo tras CI verde; #810 sigue abierto hasta llegar al 90% combinado.
