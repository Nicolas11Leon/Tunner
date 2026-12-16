# Plan DSP-04: transiciones de ganancia y silencio

- **ID del Plan:** PLAN-GLOBAL-DSP-2026-650
- **Título de la Implementación:** De-zippering de controles del motor
- **Fase del Proyecto:** Global, motor existente
- **Estado:** Bloqueado: refactor LOC y compatibilidad ABI pendientes
- **ADR Relacionado:** N/A: se reutiliza el mecanismo de rampa existente, sin cambio arquitectónico.
- **Documento Funcional Base:** [Especificación DSP-04](../03_technical_specifications/dsp_04_dezippering.md)

La [auditoría de LOC y ABI](../05_audits/dsp_04_loc_abi_blocker.md) define los PR previos necesarios; el PR DSP-04 no está listo para integración.

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Reducir discontinuidades de ganancia en controles de mezcla C11 mediante transiciones por muestra y verificar continuidad entre bloques.

### 1.2 Límites del Alcance
- **Incluido:** ganancias de pista, envío, bus, master y clip; mute y solo de pista y bus; mute master; ganancias del secuenciador; pruebas de regresión.
- **Excluido:** cambios de dispositivo, saltos de transporte y creación de rutas CUE inexistentes.

## 2. Análisis de Dependencias y Tecnologías

C11 y herramientas existentes, sin bibliotecas nuevas ni cambios de Flutter o FFI. El procesamiento mantiene memoria fija y no agrega bloqueos. Las ganancias usadas por crossfader se envían mediante controles existentes.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Capa de Dominio
No se modifica el dominio Dart. Definir la interpolación y su duración en la especificación.

### Paso 2: Capa de Infraestructura / Datos
Aplicar rampas persistentes por muestra; mantener la fuente activa durante mute para preservar la continuidad temporal; retarget desde valor actual.

### Paso 3: Capa de Presentación
Sin cambios de interfaz ni contratos públicos.

### Paso 4: Pruebas, Verificación y Limpieza
Verificar rampas, reversión intermedia, bordes de bloque, silencio, controles superpuestos y ausencia de asignaciones y mutex en callback; ejecutar análisis y pruebas disponibles.

## 4. Estrategia de Rollback

Base Git: `b5b6b079ef59cd33bd824ca0bf24db926a5c6de0`. Revertir el commit de la implementación si aparecen regresiones acústicas.

## 5. Criterios de Aceptación

- [ ] Sin saltos de ganancia en los controles implementados y llegada exacta al objetivo.
- [ ] Pruebas nativas y de tiempo real aprobadas; análisis y pruebas Flutter ejecutados cuando estén disponibles.
- [ ] Documentación y revisión de cambios completadas; aprobación y CI según proceso del repositorio.
