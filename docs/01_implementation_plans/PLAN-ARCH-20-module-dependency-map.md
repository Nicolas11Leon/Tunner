# Plan de implementación: mapa de dependencias de módulos

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-ARCH-2026-ARCH20`
- **Título de la Implementación:** Documentar mapa de dependencias de módulos
- **Fase del Proyecto:** `Global`
- **Estado:** `Completado`
- **ADR Relacionado:** `N/A` — se documenta arquitectura existente, sin decisión arquitectónica nueva.
- **Documento Funcional Base:** [DOC-ARCH-2026-ARCH20](../01_architecture/arch_20_module_dependency_map.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Añadir un mapa Mermaid verificable de `app/`, `core/`, `features/` y `mcp/`, mostrando su relación con los paquetes Dart locales `tunner_core` y `tunner_mcp`.

### 1.2 Límites del Alcance

- **Incluido:** inspección de manifiestos e imports; documentación técnica y este plan.
- **Excluido:** refactor de imports, cambios ejecutables, modificación de límites o dependencias, casos de uso funcionales y cambios de política arquitectónica.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de SDK:** no se incorporan versiones ni paquetes. La raíz declara Dart `^3.11.5`; los paquetes locales declaran Dart `>=3.11.0 <4.0.0`.
- **Riesgo Tecnológico:** no introduce dependencias nativas ni FFI; no afecta rendimiento. Riesgo documental: el mapa puede quedar desactualizado cuando cambien imports.
- **Fuentes:** manifiestos raíz y de paquetes, `lib/app/studio_composition_root.dart`, `lib/mcp/` y módulos de `lib/features/`.

## 3. Plan Paso a Paso de Ejecución

1. [x] Leer plantillas canónicas y delimitar alcance documental.
2. [x] Inspeccionar estado Git, directorios, manifiestos e imports representativos.
3. [x] Documentar relaciones verificadas y acoplamiento interfeature observado.
4. [x] Revisar enlaces y diff. No se ejecutan pruebas de software porque no hay cambios ejecutables.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** commit base de `codex/arch-20-dependency-map`.
- **Mitigación:** revertir el commit documental; no requiere feature flag ni restauración de datos.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Documentación técnica basada en estructura actual.
- [x] Diagrama Mermaid con core, features, app y mcp, distinguiendo paquetes locales.
- [x] Alcance solo documental; sin ADR por ausencia de decisión nueva.
- [x] Manifiestos e imports fuente contrastados.
- [x] Diff revisado y validación documental completada.
