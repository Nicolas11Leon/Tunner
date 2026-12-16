# ADR: Inyección del motor FFI en la matriz de audio

- **Estado:** Propuesto
- **Fecha:** 2026-12-10

## Contexto

La matriz de audio importaba el adaptador de reproducción Flutter para descubrir el motor FFI. Esa dependencia arrastra `dart:ui` al servidor MCP headless y bloquea su compilación AOT.

## Decisión

La raíz de composición de Flutter suministra el motor FFI del adaptador activo a la matriz. La matriz utiliza esa instancia para DSP, dispositivos y captura. El servidor headless no proporciona motor FFI.

## Consecuencias

La matriz deja de importar el adaptador Flutter, conserva el control del motor nativo explícitamente conectado y permite resolver el grafo AOT sin esa dependencia. Las composiciones adicionales deben suministrar explícitamente el motor FFI cuando usen el adaptador nativo.
