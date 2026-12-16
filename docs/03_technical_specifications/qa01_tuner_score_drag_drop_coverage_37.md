# DOC-QA01-2026-037: Cobertura del handler de drag-and-drop de partituras

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-037`
- **Título Oficial:** Cobertura de `TunerScoreDragDropHandler`
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor del proyecto

## 1. Resumen Ejecutivo

Esta tranche QA-01 cubre la recepción de partituras y audio mediante drag-and-drop en el espacio de trabajo del afinador. El artefacto LCOV de CI #1558 deja 74/142 líneas ejecutadas en `tuner_score_drag_drop_handler.dart`; la cobertura combinada `core/` + `features/` está en 73.960/82.886 (89,2310%). No hay una suite dedicada al handler.

La suite ejercita la API pública con contextos y gateways controlados, comprobando anexado, resolución de bytes, carga de paquetes, apertura y transcripción con errores. La producción no requirió cambios.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El handler coordina la prioridad de fuentes binarias, resolución desde el sistema de archivos del workspace o el gateway local, apertura frente a anexado de partituras, transcodificación de audio comprimido y transcripción de tomas grabadas. La ausencia de tests directos deja sin verificación ramas de fallback y sus efectos sobre `ScoreSession`, historial undo, callbacks de carga y estado de importación.

### 2.2 Fundamento Teórico / Físico / Musical

No se introduce teoría DSP. La suite valida manipulación y transferencia de modelos de partituras, sin alterar audio, frecuencias ni temporización musical.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Anexar cero compases no modifica el paquete ni registra un snapshot; anexar compases los reindexa desde el final y notifica el cambio.
- **REQ-02:** Resolver bytes en orden: contenido binario del payload, repositorio virtual del workspace y lector local opcional.
- **REQ-03:** Resolver paquetes por objeto directo, identificadores y título normalizado, manteniendo la precedencia documentada.
- **REQ-04:** Una caída de partitura carga el paquete o anexa sus compases según acción/modificador; un payload no resoluble devuelve fallo descriptivo.
- **REQ-05:** Una transcripción de audio importa bytes con nombre de archivo normalizado; fallos mantienen un resultado seguro y estado de importación liberado.
- **REQ-06:** Un payload de toma grabada sin bytes usa la ruta de conversión de toma solo cuando el identificador está presente.

### 3.2 Casos de Borde y Condiciones de Error

- Payload vacío o con bytes inline; ruta inexistente; workspace virtual vacío o con excepción de lectura; gateway no compatible, vacío o con excepción.
- Paquete directo, coincidencia por `songId`/`packageId`, título con mayúsculas/espacios y paquete no encontrado.
- Anexado con partitura vacía y no vacía; parser que retorna `null` o lanza excepción; extensión de audio comprimido con transcodificación vacía.
- Payload de toma inexistente o conversión que no produce paquete.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se reutilizan `SongPackage`, `HierarchicalScore`, `StudioDragPayload`, `StudioDropAction` y `StudioDropExecutionResult`; no se modifica el dominio.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Fakes deterministas para `IStudioFileBytesReader`, `IStudioWorkspaceFileSystem` y el parser permiten validar precedencia y fallos sin disco, red ni selector de plataforma.

### 4.3 Capa de Presentación (Presentation Layer)

Una suite de pruebas del coordinador usa `TunerVmContext` con servicios no-op y captura efectos mediante callbacks, estado público y `ScoreSession`.

## 5. Criterios de Rendimiento y Benchmarking

- No se modifica código de producción ni rutas de tiempo real.
- La suite es determinista, sin timers ni audio hardware; archivo de prueba menor a 700 LOC.

## 6. Plan de Pruebas y Validación (QA)

- [x] Cubrir anexado, resolución de bytes y resolución de paquetes.
- [x] Cubrir apertura/anexado de notación, transcripción y fallos observables.
- [x] Ejecutar 14 pruebas focales; cobertura local 118/142 líneas; análisis estático completo y formato limpios; archivo de prueba 505 LOC (<700).
- [ ] Revisar CI/secret scan y LCOV oficial; integrar solo cuando todos los checks estén verdes.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/tuner/presentation/controllers/tuner_score_drag_drop_handler.dart`
2. `lib/features/tuner/presentation/controllers/tuner_vm_context.dart`
3. `lib/core/drag_drop/domain/studio_drag_payload.dart`
4. `lib/core/file_system/domain/i_studio_workspace_file_system.dart`
5. LCOV oficial de CI #1558: handler 74/142; combinado 73.960/82.886.
6. CI post-merge #1560 y secret scan #585 pasaron todos los jobs tras integrar #1037.
