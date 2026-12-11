# Plan de implementación: AUD-01

- **ID del Plan:** PLAN-GLOBAL-MCP-2026-AUD01
- **Título de la Implementación:** Aislamiento AOT del servidor MCP
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR de inyección FFI](../04_adrs/0290_mcp_audio_matrix_ffi_injection.md)
- **Documento Funcional Base:** [Especificación AUD-01](../03_technical_specifications/aud_01_mcp_aot_audio_injection.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Permitir compilar y ejecutar el servidor MCP AOT sin dependencias gráficas transitivas.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido:** inyección del motor FFI en la matriz, composición gráfica y regresión AOT.
- **Excluido:** cambios de DSP, protocolo y funciones nuevas.

## 2. Análisis de Dependencias y Tecnologías

Se conservan el SDK y dependencias fijados por el proyecto; no se añade FFI ni trabajo al hilo de interfaz.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio
Sin cambios.

### Paso 2: Capa de Infraestructura / Datos
Desacoplar la matriz del adaptador gráfico y usar la instancia FFI inyectada para DSP y dispositivos.

### Paso 3: Capa de Presentación
Inyectar el FFI asociado al motor activo desde la raíz gráfica.

### Paso 4: Pruebas, Verificación y Limpieza
Compilar el servidor, ejecutar el E2E AOT y las pruebas de matriz; ejecutar análisis y pruebas generales cuando el entorno lo permita.

## 4. Estrategia de Rollback (Plan de Contingencia)

Revertir el commit que introduce la inyección si se detecta una regresión; base Git 4ce967ee9e385bec30f0851d17cd65dcb9ed114f.

## 5. Criterios de Aceptación (Definition of Done)

- El ejecutable AOT completa initialize, tools/list y cierre por EOF.
- La matriz conserva los controles nativos y pasa sus pruebas.
- La documentación se encuentra actualizada y el mantenedor aprueba el cambio antes de merge.
