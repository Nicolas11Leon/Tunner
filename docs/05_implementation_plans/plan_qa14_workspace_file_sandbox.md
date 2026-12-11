# Plan QA-14: Auditoría del sandbox de archivos

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-QA14-2026-014`
- **Título de la Implementación:** Cobertura de seguridad para rutas de workspace, proyectos y MCP
- **Fase del Proyecto:** `Global`
- **Estado:** `En Progreso`
- **ADR Relacionado:** `N/A` — no cambia la arquitectura ni adopta dependencias.
- **Documento Funcional Base:** [Especificación QA-14](../03_technical_specifications/qa14_workspace_file_sandbox_specification.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Formalizar y verificar la protección frente a path traversal en el filesystem de workspace, la importación de paquetes `.tunner` y las herramientas MCP que leen o escriben archivos.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** pruebas de regresión de rutas relativas/absolutas, enlaces simbólicos y entradas ZIP maliciosas; documentación técnica de QA.
- **Excluido (Out-of-Scope):** cambios en permisos de SO y pruebas en dispositivos físicos; el trabajo documenta la configuración declarada por manifiestos y entitlements.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** se usan Dart/Flutter y dependencias ya declaradas por el proyecto; sin nuevas dependencias.
- **Riesgo Tecnológico:** no introduce FFI ni plugins; no afecta el render ni audio. Las fixtures de symlink dependen del soporte del sistema operativo.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (Modelos Matemáticos y Entidades Puras)

- [x] No se requieren cambios de dominio.

### Paso 2: Capa de Infraestructura / Datos (Servicios y Hardware)

- [x] Revisar las guardas de paths existentes en filesystem, codec y MCP.
- [x] Añadir casos de regresión por symlink y Zip-Slip si la cobertura actual no los asegura.

### Paso 3: Capa de Presentación (ViewModels y UI Canvas)

- [x] Sin cambios de presentación.

### Paso 4: Pruebas, Verificación y Limpieza

- [x] Ejecutar pruebas focalizadas de seguridad y análisis estático.
- [x] Revisar que los tests sean portables y que las fixtures temporales se limpien.

## 4. Estrategia de Rollback (Plan de Contingencia)

Revertir únicamente los commits del plan QA-14; no hay migración persistente ni cambio de formato.

- **Punto de Restauración Git:** `4ce967ee` (rama `qa` auditada).
- **Mitigación Inmediata:** revertir la prueba/documentación si el entorno de CI no soporta la fixture; conservar los casos portables.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Código adherido a `AGENTS.md`; los cambios se limitan a la partición QA-14.
- [x] Prueba QA-14 (4/4) y análisis focalizado sin incidencias.
- [x] Especificación técnica redactada; no se requiere ADR al no cambiar arquitectura.
- [ ] PR independiente a `qa` vinculado a #818; cierre del issue se deja al mantenedor tras revisión de alcance.
