# DOC-ARCH-09: contrato de rutas del sistema de archivos

- **ID del Documento:** DOC-ARCH-2026-634
- **Título Oficial:** Rutas virtuales y asíncronas del workspace
- **Estado:** Review
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 1
- **Autor / Revisor Principal:** Codex

## 1. Resumen ejecutivo
El contrato de repositorio usa rutas relativas al workspace. En la práctica, sus nodos utilizan `/` como marcador de raíz virtual y algunos callers usan la forma sin barra inicial. El repositorio en memoria no canonicalizaba esas variantes como el repositorio de disco. Esta especificación fija una única semántica lógica compartida sin exponer rutas físicas del sistema.

## 2. Contexto y fundamento

### 2.1 Problema
Las implementaciones local y en memoria diferían en el manejo de barras, traversal y rutas con prefijo de unidad. El repositorio local también tenía una rama que reconocía rutas físicas bajo el root configurado. Eso hacía ambiguo si un parámetro era una ruta del workspace o una ruta del host.

### 2.2 Fundamento
Una ruta operativa identifica un recurso dentro del espacio de nombres del workspace. El root físico es configuración del adaptador, no parte de cada operación. Un prefijo `/` en el valor es un marcador de raíz virtual; nunca significa que el método reciba una ruta absoluta del host.

## 3. Requisitos
- **REQ-01:** `loadRootWorkspace`, CRUD, movimiento y apertura del explorador conservan firmas asíncronas `Future`.
- **REQ-02:** la ruta acepta separadores `/` o `\`, admite el marcador único `/` inicial y separadores repetidos entre segmentos, y los canonicaliza al mismo identificador virtual. Los prefijos UNC (`//` o `\\`) se rechazan.
- **REQ-03:** `.`/`..`, NUL y prefijos `X:` se rechazan antes de operar.
- **REQ-04:** disco y memoria usan la misma canonicalización, con root lógico permitido solo para operaciones que lo admiten.
- **REQ-05:** el root físico se proporciona mediante configuración del adaptador; ninguna operación usa rutas físicas del host.
- **REQ-06:** los consumidores del repositorio, incluida la persistencia de grabaciones DJ, pasan rutas lógicas y nombran sus parámetros según esa semántica.

## 4. Diseño técnico
`WorkspaceRelativePath` es un value object puro que produce un valor canónico con `/` inicial para el árbol virtual y un segmento sin raíz para resolverlo bajo el directorio físico. El adaptador local combina el segmento canónico con su root y aplica su guardia de symlink/confinamiento. El adaptador en memoria indexa los mismos valores canónicos. `StudioFileSystemRepository` documenta el contrato y permanece asíncrono.

## 5. Rendimiento y límites
La canonicalización es O(n) en longitud de la ruta, sin I/O ni asignaciones fuera de su lista de segmentos. Se ejecuta una vez por operación; el almacenamiento y la lista de directorio dominan el costo.

## 6. QA
- Parser: variantes equivalentes, raíz permitida/prohibida y entradas malformadas.
- Paridad: leer/guardar/mover/eliminar las mismas rutas con backend local y en memoria.
- Explorador: ambas implementaciones canonicalizan rutas virtuales y rechazan traversal.
- Regresión: suites `core/file_system`, `core/security/qa14_file_sandbox_regression_test.dart`, import graph/Tarjan y `flutter analyze --no-pub`.

## 7. Referencias
- [Issue #634 ARCH-09](https://github.com/Nicolas11Leon/Tunner/issues/634).
- [AGENTS.md](../../AGENTS.md), sección 3.2, Clean Architecture.
