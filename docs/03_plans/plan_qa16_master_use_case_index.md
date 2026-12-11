# Plan de implementación QA-16: índice maestro de casos de uso

- **ID del Plan:** `PLAN-GLOBAL-DOC-QA16-2026-01`
- **Título de la Implementación:** Catálogo verificable de especificaciones de casos de uso
- **Fase del Proyecto:** Global
- **Estado:** Completado
- **ADR Relacionado:** N/A; se mantiene la documentación existente sin decisión arquitectónica nueva
- **Documento Funcional Base:** [Especificación técnica QA-16](../03_technical_specifications/DOC-QA-USE-CASE-INDEX-2026-01.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Actualizar el índice maestro para que enumere exactamente los archivos de casos de uso existentes y enlace a cada uno con su título documental.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido:** Inventariar los Markdown de `docs/02_use_cases/`, actualizar su `README.md`, documentar plan y especificación técnica.
- **Excluido:** Crear, renumerar o modificar casos de uso funcionales; añadir funcionalidades o decisiones arquitectónicas.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** No aplica; cambio de documentación Markdown.
- **Riesgo Tecnológico:** No introduce dependencias nativas ni FFI. No afecta el rendimiento de la aplicación.

## 3. Plan Paso a Paso de Ejecución

1. Leer las reglas del repositorio y ambas plantillas canónicas.
2. Enumerar los archivos fuente, sus encabezados y sus identificadores históricos.
3. Generar el índice por rangos, conservando duplicados y casos fuera de secuencia.
4. Comprobar el número de entradas, la cobertura de archivos y todos los enlaces locales.
5. Ejecutar `git diff --check`.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** commit base de la rama `codex/qa-16-use-case-index`.
- **Mitigación Inmediata:** revertir el commit de documentación.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Índice completo contra el inventario real de archivos.
- [x] Enlaces locales existentes y conteo consistente.
- [x] Plan y especificación técnica redactados con las plantillas maestras.
- [x] `git diff --check` sin errores.
