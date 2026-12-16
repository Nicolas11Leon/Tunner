# Plan de implementación: puerto de audio de la matriz

- **ID del Plan:** PLAN-GLOBAL-ARCH-2026-AUDIOPORT
- **Título de la Implementación:** Aislamiento de la matriz respecto a features
- **Fase del Proyecto:** Global
- **Estado:** Completado
- **ADR Relacionado:** [Puerto de motor nativo](../04_adrs/audio_engine_port_arch01.md)
- **Documento Funcional Base:** [Especificación](../03_technical_specifications/arch_01_audio_engine_port.md)

## 1. Alcance y Objetivos de la Implementación
### 1.1 Objetivo Primario
Eliminar imports de `features` desde la matriz preservando sus controles nativos y compilación AOT.
### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido:** puertos, adaptadores existentes, matriz y pruebas.
- **Excluido:** cambios DSP o de interfaz visual.

## 2. Análisis de Dependencias y Tecnologías
Sin nuevas dependencias ni enlaces FFI; se usan los SDK y adaptadores existentes.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)
### Paso 1: Capa de Dominio
- [x] Contratos `INativeAudioEnginePort` y `INativeAudioEngineProvider` definidos en `core/audio/domain`.
### Paso 2: Capa de Infraestructura / Datos
- [x] Adaptadores implementan/exponen los contratos y la matriz usa inyección tipada sin imports de `features`.
### Paso 3: Capa de Presentación
- [x] Sin cambios requeridos.
### Paso 4: Pruebas, Verificación y Limpieza
- [x] Se retiraron solo las dos entradas obsoletas de `StudioAudioDeviceMatrixService` del allowlist ARCH-01.
- [x] La prueba del grafo de imports y la prueba de wiring nativo pasaron; `flutter analyze` terminó sin observaciones en los cuatro archivos relevantes.

## 4. Estrategia de Rollback (Plan de Contingencia)
Revertir el commit; base 4ce967ee9e385bec30f0851d17cd65dcb9ed114f.

## 5. Criterios de Aceptación (Definition of Done)
Sin import de features en matriz, controles y captura conservados; pruebas de grafo/wiring y análisis verificados. La revisión del mantenedor queda pendiente antes de merge.
