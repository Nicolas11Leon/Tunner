# Plan de implementación: AUD-04

- **ID del Plan:** PLAN-GLOBAL-MCP-2026-AUD04
- **Título de la Implementación:** Procedencia verificable del MCP AOT
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no se modifica arquitectura ni dependencias.
- **Documento Funcional Base:** [Procedencia MCP AOT](../03_technical_specifications/AUD-04_procedencia_mcp_aot.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Detectar binarios antiguos usando una revisión esperada independiente y registrar los datos reales del proceso.

### 1.2 Límites del Alcance

- **Incluido:** job MCP AOT, selección y validación del ejecutable E2E, documentación y pruebas de regresión.
- **Excluido:** cambios al protocolo, motor de audio, despliegue y firma de binarios.

## 2. Análisis de Dependencias y Tecnologías

Se conservan las versiones del repositorio, Flutter 3.41.9 y el script AOT existente. No se introducen bibliotecas ni FFI. La compilación AOT en qa depende de la corrección AUD-01 (#842).

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Capa de Dominio

- [x] No se modifica el dominio.

### Paso 2: Capa de Infraestructura / Datos

- [ ] Pasar el SHA del evento al compilador y al E2E.
- [ ] Rechazar rutas explícitas inválidas y evitar reutilización implícita de binarios locales.

### Paso 3: Capa de Presentación

- [ ] Registrar hash y conteo de módulos reportados por el proceso.

### Paso 4: Pruebas, Verificación y Limpieza

- [ ] Probar éxito, discrepancia y ausencia del binario; ejecutar análisis y documentar límites.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `4ce967ee9e385bec30f0851d17cd65dcb9ed114f`.
- **Mitigación Inmediata:** revertir el commit de AUD-04.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] CI compara el SHA esperado con el reportado y registra conteo de módulos.
- [ ] No se seleccionan binarios obsoletos implícitamente; errores se propagan.
- [ ] Pruebas y análisis completados, con dependencias y límites registrados.
- [ ] Aprobación del mantenedor antes del merge.
