# QA-14 Workspace File Sandbox Specification

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-014`
- **Título Oficial:** Auditoría de confinamiento de rutas en importación, proyectos y MCP
- **Estado:** `Review`
- **Fecha de Creación:** `2026-12-11`
- **Última Modificación:** `2026-12-11`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

Esta especificación define la validación reproducible del sandbox de archivos local que comparten el explorador de proyectos, el codec de paquetes `.tunner` y las herramientas MCP. La auditoría cubre traversal, rutas absolutas, nombres malformados y escapes mediante enlaces simbólicos en operaciones de lectura y escritura.

El objetivo es que una ruta rechazada nunca alcance un recurso fuera del workspace y que los paquetes importados no introduzcan entradas ZIP que escapen de su raíz lógica.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Los paths proceden de archivos del usuario, proyectos empaquetados y solicitudes JSON-RPC. Validar solo la presencia de `..` no basta: rutas absolutas, separadores Windows y enlaces simbólicos pueden eludir validaciones textuales. El riesgo existe en desktop y móvil allí donde el adaptador ofrece acceso a disco; MCP usa además un root explícito.

### 2.2 Revisión de permisos de plataforma

La revisión de manifiestos y entitlements encontró:

- Android declara `RECORD_AUDIO`; no declara permisos de almacenamiento compartido (`READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE` o `MANAGE_EXTERNAL_STORAGE`).
- iOS declara acceso al micrófono y no declara permisos de biblioteca multimedia o almacenamiento compartido.
- macOS mantiene `com.apple.security.app-sandbox` y `com.apple.security.files.user-selected.read-write`, limitado a archivos elegidos por el usuario; no se observó entitlement de acceso amplio a todo el disco.
- Los runners Linux y Windows no declaran capacidades de filesystem en los manifiestos revisados. La aplicación sigue sometida a los permisos del usuario del proceso; esto no constituye un sandbox del sistema operativo.

Esta revisión es estática sobre manifiestos del repositorio. No acredita comportamiento en dispositivos físicos, distribución con firma/notarización ni permisos efectivos de cada portal/selector de archivos.

### 2.3 Fundamento Teórico / Físico / Musical

No aplica: el control es de seguridad del sistema de archivos. La contención se decide sobre rutas canónicas. Una ruta está dentro de la raíz `R` solo si `T == R` o `T` comienza por `R + separador`; el prefijo de texto simple no es suficiente porque `/workspace-escape` comparte el prefijo `/workspace`.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** El repositorio de workspace rechaza segmentos `..`, `.` y bytes NUL antes de crear, leer, mover o borrar.
- **REQ-02:** Los paths resueltos, incluyendo ancestros existentes y symlinks, permanecen confinados a la raíz canónica.
- **REQ-03:** El codec de paquetes rechaza entradas ZIP absolutas, con unidad Windows o con segmentos `..`/NUL, incluyendo variante con `\\`.
- **REQ-04:** Las herramientas MCP de filesystem y proyecto devuelven `securityViolation` para intentos de acceso por traversal, absoluto externo o symlink externo.
- **REQ-05:** Las rutas válidas dentro del workspace siguen siendo accesibles.

### 3.2 Casos de Borde y Condiciones de Error

- Rutas relativas POSIX y Windows; unidad `C:`; doble separador y segmentos `.`/`..`.
- Enlaces simbólicos de archivo y directorio hacia fuera, hacia dentro y colgantes.
- Colisión de prefijo entre el workspace y un directorio hermano.
- Fallback por plataforma sin soporte de symlink: se omite únicamente esa variante de fixture, manteniendo las verificaciones textuales.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

No cambia. La prueba verifica contratos existentes; el dominio no accede al sistema operativo.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

La validación se apoya en `LocalDiskStudioFileSystemRepository` para canonizar y confinar paths, `TunnerPackageCodecService` para validar entradas ZIP y `WorkspacePathGuard` para las operaciones MCP.

### 4.3 Capa de Presentación (Presentation Layer)

No cambia. Los errores de seguridad se mantienen en las capas de datos/protocolo.

## 5. Criterios de Rendimiento y Benchmarking

No se agrega trabajo al bucle de audio ni al render. La auditoría es de pruebas automatizadas; las verificaciones de filesystem se mantienen en operaciones de archivo existentes.

## 6. Plan de Pruebas y Validación (QA)

- [x] Pruebas unitarias de traversal y nombres absolutos del workspace.
- [x] Pruebas de symlink para lectura/escritura, cuando el SO permita crearlos.
- [x] Pruebas ZIP-Slip con separadores POSIX y Windows.
- [x] Pruebas MCP para operaciones de archivo y proyecto.
- [x] `flutter analyze --no-pub` y pruebas focalizadas en el entorno de integración.

## 7. Referencias Técnicas y Bibliografía

1. Issue [#818 — QA-14](https://github.com/Nicolas11Leon/Tunner/issues/818).
2. OWASP Path Traversal: validación de rutas y canonización.
