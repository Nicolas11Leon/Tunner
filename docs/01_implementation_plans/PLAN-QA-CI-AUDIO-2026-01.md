# PLAN-QA-CI-AUDIO-2026-01 · Corrección de fallos de CI de audio

- **ID del Plan:** `PLAN-QA-CI-AUDIO-2026-01`
- **Título de la Implementación:** Corrección de inyección de captura y expectativas de CI
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; se conserva el contrato de inyección existente
- **Documento Funcional Base:** [DOC-QA-CI-AUDIO-2026-01](../03_technical_specifications/DOC-QA-CI-AUDIO-2026-01.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Corregir fallos reproducibles de pruebas de captura de audio y telemetría, y sincronizar la lista de deuda arquitectónica con las dependencias ya presentes en el árbol de `qa`.

### 1.2 Límites del Alcance

- **Incluido:** conservar el servicio de captura inyectado; probar la telemetría contra la matriz configurada; registrar límites arquitectónicos existentes en el allowlist de deuda.
- **Excluido:** migrar módulos nativos entre capas o eliminar ciclos arquitectónicos existentes.

## 2. Análisis de Dependencias y Tecnologías

- Dart SDK: versión fijada por el repositorio.
- Flutter SDK: versión estable fijada por CI.
- No se agregan dependencias ni llamadas nativas nuevas.
- La captura concreta mantiene el tap FFI opcional; las implementaciones inyectadas conservan su propio ciclo de vida.

## 3. Plan Paso a Paso de Ejecución

1. Cambiar el campo interno de captura al contrato `IStudioMasterCaptureService` y conservar el objeto inyectado.
2. Adjuntar el tap de bus únicamente cuando el objeto concreto soporte esa extensión.
3. Hacer que la prueba del kernel valide valores reales de sample rate y buffer.
4. Registrar las violaciones de arquitectura preexistentes con sus identificadores de remediación.
5. Ejecutar análisis y pruebas dirigidas, luego CI completo en GitHub.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** commit padre de este plan.
- **Mitigación Inmediata:** revertir el commit.

## 5. Criterios de Aceptación

- Las pruebas de captura y MCP reciben la implementación inyectada.
- La prueba de telemetría acepta la configuración real de la matriz.
- El chequeo de arquitectura distingue la deuda existente de regresiones nuevas.
- Análisis, pruebas dirigidas y CI completan sin errores nuevos.
