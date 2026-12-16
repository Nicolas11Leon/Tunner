# Plan de Implementación: ARCH-21 LOC límite en CI

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-ARCH21-2026-01`
- **Título de la Implementación:** `Comprobar hasta 700 LOC en fuentes modificadas`
- **Fase del Proyecto:** `Global`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR-0291](../04_adrs/0291_arch21_loc_limit_changed_sources_ci.md)
- **Documento Funcional Base:** [DOC-ARCH-2026-21](arch_21_loc_limit_ci.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Aplicar automáticamente el límite inclusivo de 700 líneas a las unidades fuente introducidas o cambiadas en un PR, con fallo de CI legible y ejecución local reproducible.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Script Python sin dependencias, integración al workflow CI, test funcional del caso de uso y documentación ARCH-21.
- **Excluido (Out-of-Scope):** Refactor de archivos grandes no modificados, escaneo global de deuda, cambios de arquitectura de producto y nuevos hooks obligatorios instalables.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Python 3 estándar disponible en runner Ubuntu; Git ya forma parte del checkout. Sin dependencia Dart/Flutter adicional.
- **Riesgo Tecnológico:** No introduce dependencias nativas ni FFI. No afecta rendimiento del bucle principal Flutter; opera solo en CI/desarrollo.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (Modelos Matemáticos y Entidades Puras)
- [x] No aplica: regla de ingeniería, sin entidades de producto.

### Paso 2: Capa de Infraestructura / Datos (Servicios y Hardware)
- [x] Crear analizador de diff por status NUL, filtrado de rutas fuente y conteo físico de líneas.
- [x] Añadir paso CI de PR, reutilizando refs checkout disponibles.

### Paso 3: Capa de Presentación (ViewModels y UI Canvas)
- [x] No aplica: la salida legible de Actions es la interfaz del resultado.

### Paso 4: Pruebas, Verificación y Limpieza
- [x] Validar límites 700/701 y estados renombrado/eliminado.
- [x] Ejecutar validaciones relevantes y revisar el diff.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** revertir el commit de ARCH-21.
- **Mitigación Inmediata:** revertir únicamente la invocación CI y el script; el test incremental se elimina con el mismo revert. No cambia archivos de producto.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Código adherido a `AGENTS.md`; límite inclusivo y filtro de fuentes documentados.
- [x] Sin busy-waiting en hilos o isolates; no aplica.
- [x] Pruebas de límite y estados Git correctas.
- [x] Documentación técnica, caso de uso y ADR redactados.
- [x] Análisis estático aplicable y `git diff --check` sin errores.
- [ ] PR independiente dirigido a `qa`, con `Closes #646`.
