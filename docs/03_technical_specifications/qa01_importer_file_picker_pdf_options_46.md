# Especificación QA-01: selector local y opciones PDF del importador (paso 46)

- **ID del Documento:** DOC-QA01-2026-046
- **Título Oficial:** Cobertura del selector local y opciones avanzadas de importación PDF
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Mantenedor Tunner

## 1. Resumen Ejecutivo (Executive Summary)

Esta tranche cubre dos superficies pequeñas del importador universal que no tienen prueba directa suficiente: la resolución del selector de archivos y el panel de opciones avanzadas PDF/OMR. Las pruebas comprobarán salidas observables y el despacho de controles sin introducir cambios funcionales.

El selector debe regresar los bytes y el nombre del archivo elegido, o `null` al cancelar, faltar los bytes o producirse una excepción. El panel debe reenviar los cambios de páginas, política de repetición y configuración OMR por sus callbacks.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El LCOV oficial del PR #1056 reporta `score_import_file_picker.dart` en 0/6 líneas y `pdf_import_options_panel.dart` en 26/58. Son rutas de importación y reconocimiento con resultados observables que deben verificarse ante selección, cancelación, error y cambios de configuración.

### 2.2 Fundamento Teórico / Físico / Musical

No se introduce procesamiento acústico ni fórmula nueva. Las opciones OMR representan preferencias de reconocimiento; su valor debe conservarse al ser elegido en la presentación. Los límites de páginas son inclusivos según `PdfImportOptions` y se validan en su capa de dominio, fuera del alcance de esta tranche.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** El selector devuelve bytes y nombre sin alterar los datos del gateway.
- **REQ-02:** Cancelación, resultado sin bytes y excepción regresan `null`; la excepción se registra mediante `IStudioLogger`.
- **REQ-03:** Las extensiones admitidas entregadas al gateway incluyen formatos de audio, score y PDF definidos por el importador.
- **REQ-04:** Los campos de primera y última página notifican el texto ingresado.
- **REQ-05:** Política de repeticiones, perfil OMR, toggles y umbral notifican sus cambios con los tipos correctos.
- **REQ-06:** Un diagnóstico opcional se muestra en el panel; la ausencia del diagnóstico no añade texto de error.

### 3.2 Casos de Borde y Condiciones de Error

Se verifican gateway no-op, usuario cancela, selección sin bytes y excepción capturada. En el panel se comprueba el callback nulo de los dropdowns, y se conserva el estado de controles OMR que no se modifican al cambiar un toggle.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se reutilizan `PlatformPickedFile`, `PdfRepeatPolicy` y `OmrRecognitionOptions`; no hay cambios de entidades ni contratos.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Se inyecta un fake de `IPlatformFileGateway` en pruebas. No se invoca el selector nativo ni filesystem real.

### 4.3 Capa de Presentación (Presentation Layer)

`PdfImportOptionsPanel` se prueba como widget mediante keys y callbacks capturados. `ScoreImportFilePicker` se prueba directamente como servicio asíncrono.

## 5. Criterios de Rendimiento y Benchmarking

No se modifica trabajo de audio ni se agregan dependencias o bucles. Los tests son deterministas y no dependen del sistema operativo.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Suite focal de picker y panel PDF aprobada.
- [ ] Analyzer, formato y `git diff --check` limpios.
- [ ] LCOV focal y oficial de PR registrados; CI y secret scan completos antes de integrar.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/universal_importer/presentation/score_import_file_picker.dart`
2. `lib/features/universal_importer/presentation/pdf_import_options_panel.dart`
3. `lib/features/universal_importer/domain/pdf_import_options.dart`
4. `lib/features/universal_importer/domain/omr_recognition_options.dart`
