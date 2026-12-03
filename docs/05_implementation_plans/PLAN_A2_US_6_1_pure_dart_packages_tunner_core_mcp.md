# Plan de Implementacion: A2-US-6.1 Paquetes Dart Puros tunner_core y tunner_mcp

- **ID del Plan:** PLAN-FASE6-TUNNER-CORE-MCP-2026-01
- **Titulo de la Implementacion:** Creacion y Aislamiento de Paquetes Dart Puros tunner_core y tunner_mcp
- **Fase del Proyecto:** Fase 6 (Arquitectura Modular y Servidor MCP AOT Autonomo)
- **Estado:** Aprobado
- **ADR Relacionado:** [0253_pure_dart_packages_tunner_core_and_tunner_mcp.md](../04_adrs/0253_pure_dart_packages_tunner_core_and_tunner_mcp.md)
- **Documento Funcional Base:** [DOC_A2_US_6_1_pure_dart_packages_tunner_core_mcp.md](../03_technical_specifications/DOC_A2_US_6_1_pure_dart_packages_tunner_core_mcp.md)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
Modularizar la logica de dominio musical y el servidor Model Context Protocol (MCP) en paquetes Dart puros independientes (`packages/tunner_core` y `packages/tunner_mcp`), eliminando cualquier dependencia de `flutter`, `dart:ui` o hooks de compilacion en los binarios CLI y asegurando ejecucion nativa AOT limpia y determinista.

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Creacion de `packages/tunner_core` con primitivos puros de dominio musical y cero dependencias de Flutter.
  - Creacion de `packages/tunner_mcp` dependiendo de `packages/tunner_core` via ruta relativa (`path: ../tunner_core`).
  - Creacion del script ejecutable `tool/build_mcp.sh` para compilacion AOT limpia (`dart build cli`).
  - Redaccion de la bateria de pruebas de validacion estructural en `test/mcp/a2_us_6_1_pure_dart_packages_test.dart`.
- **Excluido (Out-of-Scope):**
  - Modificacion de la UI principal de Flutter en `lib/features/`.
  - Cambios en el pipeline de CI/CD mas alla de verificar compatibilidad con los nuevos paquetes.

---

## 2. Analisis de Dependencias y Tecnologias

- **Versiones de Librerias / SDKs:**
  - Dart SDK: `>=3.11.0 <4.0.0`
  - Zero dependencias de paquetes Flutter (`flutter`, `flutter_test`, `dart:ui`).
- **Riesgo Tecnologico:**
  - Ninguno. La separacion asegura que `dart compile` y `dart build cli` no activen hooks de construccion de Flutter.

---

## 3. Plan Paso a Paso de Ejecucion (Step-by-Step Roadmap)

### Paso 1: Documentacion y ADR
- [x] Redactar plan de implementacion, especificacion tecnica, ADR 0253 y caso de uso 238.

### Paso 2: Creacion de Paquetes Dart Puros
- [ ] Crear `packages/tunner_core/pubspec.yaml` y `packages/tunner_core/lib/tunner_core.dart`.
- [ ] Crear `packages/tunner_mcp/pubspec.yaml` y trasladar / estructurar `packages/tunner_mcp/lib/` y punto de entrada.
- [ ] Crear script `tool/build_mcp.sh`.

### Paso 3: Pruebas y Validacion
- [ ] Escribir `test/mcp/a2_us_6_1_pure_dart_packages_test.dart`.
- [ ] Ejecutar `dart test` y verificar que los paquetes son 100% puros Dart.

---

## 4. Estrategia de Rollback (Plan de Contingencia)
- **Punto de Restauracion Git:** Rama base `origin/qa`.
- **Mitigacion Inmediata:** Reversion de commits del paquete si se detecta discrepancia en importaciones de Flutter.

---

## 5. Criterios de Aceptacion (Definition of Done)
- [ ] Cero dependencias de Flutter en `packages/tunner_core` y `packages/tunner_mcp`.
- [ ] Cero emojis en archivos de codigo, tests, ADRs y planes.
- [ ] Test `test/mcp/a2_us_6_1_pure_dart_packages_test.dart` aprobado exitosamente.
