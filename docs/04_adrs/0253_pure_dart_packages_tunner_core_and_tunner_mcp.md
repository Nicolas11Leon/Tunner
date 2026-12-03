# ADR 0253: Creacion de Paquetes Dart Puros tunner_core y tunner_mcp

- **Estado:** Aceptado
- **Fecha:** 2026-12-03
- **Fase:** Fase 6

---

## Contexto
El servidor MCP y las entidades de dominio musical compartian codigo dentro del arbol principal de la aplicacion Flutter, lo cual generaba acoplamiento innecesario y complicaciones con los hooks de construccion de Flutter al compilar binarios AOT CLI puros (`dart build cli`).

## Decisión
Se decide extraer y aislar:
1. `packages/tunner_core`: Contiene la logica de dominio musical puro en Dart, sin dependencias de Flutter ni `dart:ui`.
2. `packages/tunner_mcp`: Contiene la infraestructura del servidor Model Context Protocol, dependiendo de `tunner_core`.
3. `tool/build_mcp.sh`: Script estandarizado para compilacion AOT de la CLI.

## Consecuencias
- **Positivas:** Compilacion AOT mas rapida y limpia, separacion estricta de responsabilidades entre dominio musical y presentacion Flutter, y cumplimiento robusto de arquitectura modular.
- **Negativas:** Requiere mantenimiento de dependencias locales por ruta (`path`).
