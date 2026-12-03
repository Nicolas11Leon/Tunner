# Caso de Uso 238: Aislamiento y Ejecucion de Paquetes Dart Puros tunner_core y tunner_mcp

- **ID:** UC-238
- **Titulo:** Aislamiento de paquetes Dart puros tunner_core y tunner_mcp para entornos headless y AOT
- **Fase:** Fase 6

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
graph TD
    Developer["Desarrollador / CI Pipeline"] -->|Ejecuta tool/build_mcp.sh| BuildScript["Script de Compilacion AOT"]
    BuildScript -->|Compila packages/tunner_mcp| McpBinary["Binario CLI AOT tunner_mcp"]
    McpBinary -->|Depende de| TunnerCore["packages/tunner_core (Pure Dart)"]
```

## 2. Diagrama de Secuencia / Flujo (Mermaid)

```mermaid
sequenceDiagram
    participant CI as Pipeline CI / Dev
    participant Script as tool/build_mcp.sh
    participant MCP as packages/tunner_mcp
    participant Core as packages/tunner_core

    CI->>Script: Ejecuta compilacion AOT
    Script->>MCP: Resuelve dependencias (path: ../tunner_core)
    MCP->>Core: Importa modelos de dominio musical puro
    Script->>CI: Genera binario ejecutable sin dependencias de Flutter
```

---

## 3. Precondiciones y Postcondiciones

- **Precondiciones:**
  - SDK de Dart instalado y configurado.
  - Estructura de paquetes en `packages/tunner_core` y `packages/tunner_mcp` establecida.
- **Postcondiciones:**
  - Binario AOT compilado exitosamente sin advertencias de hooks de Flutter.
  - Pruebas unitarias de aislamiento pasando al 100%.

---

## 4. Flujo Principal
1. El sistema verifica que `packages/tunner_core` y `packages/tunner_mcp` no contienen referencias a `flutter` o `dart:ui`.
2. Se ejecuta `tool/build_mcp.sh` para compilar la CLI.
3. El servidor MCP responde correctamente a peticiones JSON-RPC utilizando `tunner_core`.

---

## 5. Flujos Alternativos y de Error
- **Error 1:** Presencia de importaciones de `package:flutter/` en `tunner_core`.
  - *Respuesta:* El test estructural `test/mcp/a2_us_6_1_pure_dart_packages_test.dart` falla inmediatamente indicando la violacion de aislamiento.
