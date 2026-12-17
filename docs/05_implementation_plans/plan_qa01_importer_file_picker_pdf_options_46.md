# Plan QA-01: selector local y opciones PDF (paso 46)

- **ID del Plan:** PLAN-GLOBAL-QA01-IMPORTER-PDF-2026-046
- **Título de la Implementación:** Cubrir selector de archivos y opciones PDF del importador
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no se añade decisión arquitectónica
- **Documento Funcional Base:** [Especificación del paso 46](../03_technical_specifications/qa01_importer_file_picker_pdf_options_46.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Aumentar la cobertura de comportamiento del importador ejercitando el selector local (6 líneas descubiertas) y callbacks del panel PDF/OMR (32 líneas descubiertas según LCOV del PR #1056).

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Crear pruebas focales de `ScoreImportFilePicker` para éxito, cancelación, bytes ausentes y errores.
  - Crear pruebas widget de las opciones PDF/OMR para campos, política, perfil, toggles, umbral y diagnóstico.
  - Actualizar el tracker QA-01 con el CI y delta oficial.
- **Excluido (Out-of-Scope):**
  - Cambiar producción, reconocimiento OMR, formatos admitidos o algoritmos de importación.
  - Alterar gates LCOV, excluir código o declarar terminado QA-01 antes de 90%.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Se usan Flutter/Dart fijados por CI y paquetes ya instalados.
- **Riesgo Tecnológico:** No agrega FFI ni dependencias y no toca el procesamiento en tiempo real. Las pruebas usan fakes y callbacks de widget.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio
- [x] Reutilizar contratos `PdfImportOptions`, `OmrRecognitionOptions` y `PlatformPickedFile`.

### Paso 2: Capa de Infraestructura / Datos
- [ ] Implementar un gateway fake que entregue selección, cancelación, bytes ausentes o error, y un logger capturador.

### Paso 3: Capa de Presentación
- [ ] Probar cambios de página, política de repetición, perfil OMR, toggles, slider y diagnóstico del panel.

### Paso 4: Pruebas, Verificación y Limpieza
- [ ] Ejecutar suites focales y análisis estático.
- [ ] Revisar CI/secret scan y medir LCOV oficial.
- [ ] Corregir fallos de CI antes de integrar el PR a `qa`.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `6f1e7975255aaec7ad2a008c247f793de62849ed` (merge de PR #1056 en `qa`).
- **Mitigación Inmediata:** Revertir la tranche de pruebas y documentación si genera inestabilidad en suites del importador.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Cambios conformes a `AGENTS.md`.
- [ ] Pruebas focales y análisis estático pasan.
- [ ] Tracker actualizado con LCOV oficial de PR/posmerge.
- [ ] CI y secret scan completos en verde; PR integrada mediante squash.
