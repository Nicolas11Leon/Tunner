# Especificacion Tecnica: A2-US-6.1 Paquetes Dart Puros tunner_core y tunner_mcp

- **ID del Documento:** DOC-FASE6-TUNNER-CORE-MCP-2026-01
- **Titulo Oficial:** Arquitectura de Paquetes Dart Puros para tunner_core y tunner_mcp
- **Estado:** Approved
- **Fecha de Creacion:** 2026-12-03
- **Fase Asociada:** Fase 6
- **Autor:** Equipo de Arquitectura Tunner

---

## 1. Resumen Ejecutivo
Este documento especifica la arquitectura y diseno tecnico para separar los primitivos del dominio musical y el protocolo Model Context Protocol (MCP) en paquetes Dart puros (`packages/tunner_core` y `packages/tunner_mcp`). Esto elimina dependencias cruzadas con el framework Flutter y garantiza compilacion AOT limpia para servidores CLI headless.

---

## 2. Contexto del Problema y Justificacion
Las aplicaciones de audio de alta precision requieren que los modulos de procesamiento algoritmico y comunicacion headless operen sin sobrecarga de GUI ni hooks de Flutter (`dart:ui`). La creacion de `tunner_core` y `tunner_mcp` como paquetes puros Dart resuelve la exclusion de dependencias graficas y permite ejecucion confiable en contenedores o servidores CI/CD.

---

## 3. Especificacion Funcional y Requerimientos
- **REQ-01:** `packages/tunner_core` no debe contener ninguna referencia a `package:flutter/` o `dart:ui`.
- **REQ-02:** `packages/tunner_mcp` debe depender unicamente de `tunner_core` y paquetes de infraestructura puramente Dart (`args`, `meta`, etc.).
- **REQ-03:** El script `tool/build_mcp.sh` debe compilar el binario AOT de forma determinista.

---

## 4. Diseño Técnico
- `packages/tunner_core/lib/tunner_core.dart`: Exporta clases de dominio musical puro (frecuencias, notas, intervalos, temperamentos).
- `packages/tunner_mcp/lib/tunner_mcp.dart`: Contiene la implementacion de transporte stdio, protocolo JSON-RPC y modulos MCP de Tunner.
- `tool/build_mcp.sh`: Script ejecutable estandar para compilacion AOT.

---

## 5. Criterios de Rendimiento
- Tiempo de arranque del servidor MCP AOT $\le 50\text{ ms}$.
- Uso cero de memoria grafica o hilos UI en los paquetes puros.
