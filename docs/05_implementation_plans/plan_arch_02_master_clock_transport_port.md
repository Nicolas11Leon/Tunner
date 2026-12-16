# Plan de implementación: puerto de transporte del reloj

- **ID del Plan:** PLAN-GLOBAL-ARCH-2026-CLOCKPORT
- **Título de la Implementación:** Inversión de dependencia del reloj maestro
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** [Puerto de transporte](../04_adrs/clock_transport_port_arch02.md)
- **Documento Funcional Base:** [Especificación](../03_technical_specifications/arch_02_master_clock_transport_port.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Eliminar la dependencia del reloj de `core` a la implementación FFI de `features` conservando la sincronización existente.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido:** puerto de transporte, contrato de secuenciador, reloj y regresiones.
- **Excluido:** cambios de algoritmo de reloj y comportamiento DSP.

## 2. Análisis de Dependencias y Tecnologías

Se conservan los SDK y bibliotecas actuales; no se incorporan dependencias ni llamadas FFI nuevas.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio
Definir el puerto mínimo y extenderlo desde el contrato de secuenciador.

### Paso 2: Capa de Infraestructura / Datos
Inyectar el puerto al reloj manteniendo los comandos y las guardas de disponibilidad.

### Paso 3: Capa de Presentación
Sin cambios.

### Paso 4: Pruebas, Verificación y Limpieza
Probar el contrato con un falso disponible y no disponible; ejecutar análisis y regresiones aplicables.

## 4. Estrategia de Rollback (Plan de Contingencia)

Revertir el commit del puerto; base Git 4ce967ee9e385bec30f0851d17cd65dcb9ed114f.

## 5. Criterios de Aceptación (Definition of Done)

- El reloj no importa `features`.
- Los comandos nativos mantienen sus secuencias y guardas.
- Las pruebas y la documentación quedan disponibles para revisión y aprobación del mantenedor.
