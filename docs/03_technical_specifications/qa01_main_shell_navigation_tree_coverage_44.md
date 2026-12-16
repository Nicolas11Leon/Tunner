# Especificación QA-01: árbol de navegación del shell

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-044`
- **Título Oficial:** Cobertura de comportamiento del árbol de navegación principal
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / Mantenedor principal

## 1. Resumen Ejecutivo

`MainShellNavigationTree` arma las secciones del explorador lateral, convierte archivos en cargas de arrastre canónicas, permite ordenar activos en carpetas y despacha navegación hacia herramientas y vistas. El LCOV oficial posmerge de CI #1588 registra 175/239 líneas cubiertas (73,22%). La suite de drag and drop existente prueba el mapper y wrappers con callback inyectado, pero no recorre el movimiento local por defecto ni varias acciones de selección del árbol.

Esta tranche añade cobertura de pruebas para efectos observables sobre el filesystem, destinos y callbacks de navegación. Al reejecutar la regresión DND existente de forma aislada, se reprodujo que el test pulsa un archivo fuera del viewport; su fixture ampliará el viewport para incluir el archivo y la carpeta destino antes de interactuar, y aislará el directorio de documentos de la persistencia del host. El alcance se limita a verificar comportamiento preexistente; no incorpora capacidades funcionales nuevas.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El árbol contiene ramas para movimientos unitarios y por lote, elementos inexistentes o ya ubicados en la carpeta destino, selección de partituras/grabaciones y navegación a herramientas. Estas rutas permanecen parcial o totalmente sin ejecutar en las pruebas actuales, por lo que regresiones de organización y despacho pueden escapar de CI.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica: el componente organiza navegación e interacciones UI; no procesa señal acústica ni realiza cálculo musical.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** El mapper de archivos conserva identidad y tipo canónico, ruta/extensión y metadatos opcionales existentes.
- **REQ-02:** Al soltar un elemento válido sobre una carpeta sin callback personalizado, el árbol mueve el nodo usando el servicio de filesystem y devuelve un resultado de éxito con el texto y undoLabel correspondientes.
- **REQ-03:** El movimiento por lote mueve solo nodos existentes que no sean la carpeta destino y reporta la cantidad movida.
- **REQ-04:** Payloads sin nodo movible, inexistentes o con destino igual al origen no alteran el filesystem y reportan el resultado neutro esperado.
- **REQ-05:** Las acciones de selección verificables conservan navegación a la pestaña asociada y efectos públicos de estado, sin depender de hardware o servicios de red.

### 3.2 Casos de Borde y Condiciones de Error

- Elemento inexistente en el filesystem.
- Payload por lote con mezcla de nodos válidos, inexistentes y dirigidos a sí mismos.
- Soltar un nodo en su carpeta actual o sobre el mismo identificador.
- Payload cuya metadata no contiene `nodeId` y requiere fallback a `id`.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Se usan `StudioDragPayload`, `StudioDropExecutionResult`, `StudioFileSystemNode` y descriptores de destino existentes; no cambian sus contratos.

### 4.2 Capa de Infraestructura / Datos

Las pruebas usan `MemoryStudioFileSystemRepository` y `StudioWorkspaceFileSystemService`; no acceden al filesystem real ni al hardware.

### 4.3 Capa de Presentación

Widget tests montan `MainShellNavigationTree`/`StudioTreeView` dentro de `MaterialApp` y verifican callbacks públicos, resultado de drop y estado observable del árbol.

## 5. Criterios de Rendimiento y Benchmarking

Sin cambios al rendering o procesamiento en producción; no se requiere benchmark DSP. Las pruebas deben ser deterministas y no introducir loops de polling.

## 6. Plan de Pruebas y Validación (QA)

- [x] Suite focal prueba movimiento unitario y por lote, no-op y nodos ausentes; otra prueba verifica selección de cinco rutas de navegación públicas.
- [x] Suite DND existente 4/4: fixture ampliado a 1280×3600 para incluir el archivo fuera de pantalla original; `path_provider` usa un directorio temporal controlado.
- [x] Suites focales 8/8, analyzer sin issues, Dart format, ambas pruebas <700 LOC y `git diff --check` limpio.
- [ ] LCOV focal local combinado: `main_shell_navigation_tree.dart` 187/239 frente al baseline oficial posmerge #1588 de 175/239 (+12). Confirmar LCOV oficial de PR y posmerge.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/navigation/presentation/widgets/main_shell_navigation_tree.dart`.
2. `test/features/navigation/main_shell_navigation_tree_dnd_test.dart`.
3. `docs/04_adrs/0325_qa01_coverage_scope.md`.
