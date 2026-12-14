# Plan de Implementación: DSP-21 — ABI FFI del motor C11

## Metadatos del Plan

- **ID del Plan:** `PLAN-F2-DSP21-2026-001`
- **Título de la Implementación:** Documentar el contrato público de `tunner_audio_engine.h`
- **Fase del Proyecto:** Fase 2
- **Estado:** Completado
- **ADR Relacionado:** N/A; no cambia arquitectura ni ABI
- **Documento Funcional Base:** [DOC-DSP21-2026-001](../03_technical_specifications/dsp21_c11_engine_abi.md)
- **Issue:** [#667](https://github.com/Nicolas11Leon/Tunner/issues/667)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Crear un inventario verificable de las declaraciones exportadas por `native/engine/tunner_audio_engine.h`, sus tipos, valores ABI, errores conocidos y reglas de propiedad/memoria. La cabecera C sigue siendo la fuente normativa; la documentación explicita qué debe respetar cada consumidor FFI.

### 1.2 Límites del Alcance

- **Incluido:** estructuras públicas, enumeraciones, símbolos exportados, ownership de buffers/handles, concurrencia, errores documentados y correspondencia Dart FFI.
- **Excluido:** cambiar firmas, tamaños de estructuras, códigos, implementación C, bindings Dart o APIs del secuenciador y de efectos que viven en cabeceras independientes.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Sin dependencias añadidas. Contrato C11 y bindings `dart:ffi` existentes.
- **Riesgo Tecnológico:** No se cambia ni amplía FFI; el riesgo es documentar incorrectamente el contrato vigente. Cada dato se coteja con la cabecera, la implementación C y los tipos Dart.
- **Rendimiento:** Sin impacto en callback, código generado o memoria.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Fuente normativa y tipos
- [x] Inventariar defines, enums, structs y funciones exportadas en la cabecera.
- [x] Contrastar los tipos FFI reflejados en Dart y las cabeceras incluidas.

### Paso 2: Contratos de memoria y errores
- [x] Agrupar APIs por lifecycle, dispositivos, comandos, PCM/streaming, render, telemetría, pistas/clips y decode.
- [x] Documentar ownership, duración de punteros, capacidad de buffers, sincronización SPSC y errores que el C implementa explícitamente.
- [x] Marcar como no especificados los detalles que no pueden deducirse de la cabecera/implementación; no inventar semántica.

### Paso 3: Documentación
- [x] Escribir DOC-DSP21 y enlazar issue, cabecera y bindings Dart.
- [x] Mantener el alcance estrictamente documental; no se crea UC ni ADR para una API sin cambio funcional o arquitectónico.

### Paso 4: Verificación
- [x] Revisar que cada símbolo exportado de `tunner_audio_engine.h` figure en el inventario.
- [x] Revisar enlaces Markdown, `git diff --check` y estado del worktree.
- [x] El CI de código omite diffs solo `docs/**` por `paths-ignore`; el secret scan del PR a `qa` pasa.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `origin/qa` al iniciar el worktree.
- **Mitigación Inmediata:** Revertir el commit de documentación; no existe cambio de ejecución que requiera feature flag.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Código y documentación respetan `AGENTS.md`; no se modifica código fuente.
- [x] Las firmas C siguen siendo la fuente normativa y se documentan los contratos sin inferencias no verificadas.
- [x] Estructuras, enums, funciones y propiedad de memoria tienen cobertura.
- [x] No se agrega dependencia ni trabajo al callback.
- [x] Secret scan pasa; el CI de código se omite por `paths-ignore` porque el diff solo contiene documentación.
- [ ] PR independiente hacia `qa` cierra #667.
