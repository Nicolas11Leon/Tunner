# QA-01: Cobertura de handlers MCP del Modular Rack

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-04`
- **Título Oficial:** Cobertura de comportamiento para handlers MCP del Modular Rack
- **Estado:** Review
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Mantenedor Tunner

## 1. Resumen Ejecutivo

Esta tranche agrega pruebas de comportamiento sobre las herramientas MCP existentes del Modular Rack. El LCOV consolidado de CI #1512 ubica `modular_rack_handlers.dart` en 82/184 líneas (44,57%), con 102 líneas sin ejecutar. El objetivo es cubrir rutas de señales y manejo de topología sin cambiar el comportamiento de producción.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

La suite actual verifica el flujo feliz de creación, patching, preset y restauración de topología, pero deja sin ejecutar ramas para parámetros faltantes, tipos de evento, transmisión broadcast, archivos de topología inválidos y estados inexistentes. Esas rutas determinan los errores observables por clientes MCP y merecen regresiones explícitas.

### 2.2 Fundamento

No se añaden algoritmos musicales ni constantes DSP. Las pruebas usan el rack headless y eventos atómicos existentes, con el reloj y el filesystem temporal del entorno de pruebas.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento y requerimientos

- **REQ-01:** Herramientas de ciclo de vida del módulo devuelven resultados consistentes y reportan identificadores inexistentes como parámetros inválidos.
- **REQ-02:** Las rutas de patching distinguen conexiones puntuales, broadcast, parámetros de destino incompletos y puertos inexistentes.
- **REQ-03:** La inyección de señal cubre los tipos admitidos (`temporal_clock`, `pitch_events`, `tuning_calibration`, `transport_control`, `audio_pcm`), defaults, broadcast y `signal_type` no soportado.
- **REQ-04:** La exportación inline y a archivo produce topología JSON contable; la restauración cubre datos inline, archivo válido, archivo ausente, JSON malformado y raíz no objeto.
- **REQ-05:** Los errores MCP se verifican por código y respuesta observable; no se hacen asserts sobre estado privado.

### 3.2 Casos de borde y condiciones de error

Argumentos vacíos o de tipo incorrecto, módulo/conexión/puerto ausentes, broadcast sin destino, payload no objeto, señal desconocida, ruta de archivo inexistente y contenido JSON no válido.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Sin cambios de dominio ni contratos.

### 4.2 Capa de Infraestructura / Datos

Se usan `TunnerHeadlessFacade`, `ModularRackMcpModule` y un directorio temporal aislado. No se añade filesystem de producto ni dependencia.

### 4.3 Capa de Presentación

Sin cambios de presentación.

## 5. Criterios de Rendimiento y Benchmarking

La suite debe ser determinista, no usar espera activa y no requerir hardware de audio.

## 6. Plan de Pruebas y Validación (QA)

- [x] Ejecutar suite focal de handlers junto a `mcp_studio_modules_test.dart`: 11 pruebas pasan.
- [x] `flutter analyze --no-pub` sin issues y `git diff --check` limpio.
- [x] LCOV focal del test combinado: `modular_rack_handlers.dart` subió de 82/184 a 163/184 (+81 líneas), 88,59%.
- [x] CI #1517 fusionó 890 archivos: `core/` 16.668/18.608 (89,5744%); `features/` 56.697/64.276 (88,2087%); combinado 73.365/82.884 (88,5153%). El handler quedó en 163/184.
- [ ] La meta de #810 no se alcanza todavía; con este denominador faltan 1.231 líneas cubiertas para 90%.
- [ ] Mantener #810 abierto hasta que el LCOV consolidado combinado sea al menos 90%.

## 7. Referencias Técnicas

1. `lib/mcp/modules/modular_rack/modular_rack_handlers.dart`.
2. `test/mcp/modules/mcp_studio_modules_test.dart`.
3. Issue [#810](https://github.com/Nicolas11Leon/Tunner/issues/810).
