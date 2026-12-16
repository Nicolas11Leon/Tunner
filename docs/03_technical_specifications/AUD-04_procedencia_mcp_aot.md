# Procedencia del ejecutable MCP AOT

- **ID del Documento:** DOC-MCP-2026-AUD04
- **Título Oficial:** Verificación independiente de procedencia del binario MCP
- **Estado:** Review
- **Fecha de Creación:** 2026-12-10
- **Última Modificación:** 2026-12-10
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Equipo Tunner

## 1. Resumen Ejecutivo

El E2E comprueba el hash anunciado por el proceso AOT frente al SHA suministrado independientemente por CI y registra el conteo real de módulos informado por el servidor.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Un ejecutable antiguo y su archivo BUILD_HASH pueden coincidir entre sí sin corresponder al código probado. La selección automática del binario de build local también podía reutilizar artefactos anteriores.

### 2.2 Fundamento Teórico / Físico / Musical

La comparación identifica la revisión declarada durante la compilación. No es una firma criptográfica del ejecutable ni prueba que una copia de trabajo local carezca de modificaciones.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** El job dedicado proporciona `github.sha` como `TUNNER_BUILD_HASH` tanto al script de compilación como al E2E.
- **REQ-02:** El E2E compara el hash informado por el proceso con el valor esperado independiente; nunca utiliza BUILD_HASH como fuente de verdad.
- **REQ-03:** Cuando `TUNNER_MCP_BINARY` se configura, la ruta debe existir; sin ruta explícita se compila en un directorio temporal y no se seleccionan artefactos locales previos.
- **REQ-04:** El log incluye el hash informado y el conteo de módulos obtenido de la respuesta real de salud.

### 3.2 Casos de Borde y Condiciones de Error

Una ruta explícita vacía o inexistente y un hash esperado vacío fallan claramente. Sin hash esperado se prueba un binario recién compilado sin afirmar su procedencia Git. Un hash esperado requiere una ruta explícita a un binario preparado con ese hash.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Sin cambios.

### 4.2 Capa de Infraestructura / Datos

El workflow comparte la variable de entorno a nivel de job. El E2E inicia el proceso sobre pipes y obtiene el hash de initialize y el conteo de módulos de health.

### 4.3 Capa de Presentación

Sin cambios.

## 5. Criterios de Rendimiento y Benchmarking

La compilación local temporal evita reutilizar artefactos sin verificación y puede tardar más; no afecta el audio en ejecución. No se reclaman métricas de CPU o latencia.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Verificar binario explícito inexistente y hash discrepante.
- [ ] Verificar la comparación del SHA independiente y el registro de hash y módulos con un binario válido.
- [ ] Comprobar formato, análisis y workflow; validar el E2E real tras integrar AUD-01 (#842).

## 7. Referencias Técnicas y Bibliografía

1. `.github/workflows/ci.yml`, job `mcp-aot-e2e`.
2. `scripts/build_mcp_cli.sh` y `test/mcp/e2e/mcp_aot_binary_process_e2e_test.dart`.
3. Dependencia: https://github.com/Nicolas11Leon/Tunner/pull/842.
