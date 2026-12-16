# Especificación técnica ARCH-12: Launcher del explorador del sistema

## Metadatos del Documento

- **ID del Documento:** `DOC-ARCH-2026-636`
- **Título Oficial:** `Puerto de dominio para el explorador de archivos del sistema`
- **Estado:** `Review`
- **Fecha de Creación:** `2026-12-13`
- **Última Modificación:** `2026-12-13`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

La selección de archivos ya está abstraída por `IPlatformFileGateway.pickFile()`. La apertura de un directorio en el explorador del sistema, en cambio, se inyecta hoy como una función opcional y `LocalDiskStudioFileSystemRepository` conoce los comandos de proceso de Linux, macOS y Windows. Esta especificación formaliza una capacidad de dominio `ISystemExplorerLauncher` y mueve la selección del comando de plataforma a una implementación de infraestructura.

El repositorio seguirá resolviendo y confinando la ruta solicitada al workspace antes de invocar el launcher. Las pruebas podrán usar un fake y verificar rutas sin iniciar procesos ni depender de canales nativos. No se crea un segundo puerto de selector de archivos.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

`LocalDiskStudioFileSystemRepository.openInSystemExplorer()` resuelve la ruta segura pero también escoge y ejecuta `xdg-open`, `open` o `explorer`. Un callback opcional no expresa un contrato con nombre, y deja rutas de plataforma reales en el repositorio probado. La mitad de selección de archivos de la petición está cubierta por `IPlatformFileGateway` y no se duplicará.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica: el cambio formaliza inversión de dependencias para operaciones de sistema de archivos.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** El dominio declara `ISystemExplorerLauncher` con una operación asíncrona que recibe una ruta de directorio absoluto ya resuelta y devuelve si la apertura pudo iniciarse.
- **REQ-02:** `LocalDiskStudioFileSystemRepository` conserva la resolución segura, crea el directorio requerido y delega la apertura en el launcher inyectado.
- **REQ-03:** La implementación de plataforma vive en `lib/core/file_system/data/` y usa el proceso apropiado para Linux, macOS o Windows.
- **REQ-04:** Una plataforma no soportada, un proceso no iniciable o una excepción producen `false` y un log de advertencia; no se simula éxito.
- **REQ-05:** La ruta enviada al launcher permanece dentro de la raíz canónica del workspace, incluyendo el caso de archivo que abre su carpeta padre.
- **REQ-06:** `IPlatformFileGateway` sigue siendo el puerto de selección de archivos; no se añade `IFilePickerPort` duplicado.
- **REQ-07:** Las pruebas no inician procesos reales ni dependen de plugins o ramas `FLUTTER_TEST`.

### 3.2 Casos de Borde y Condiciones de Error

- Ruta raíz abre la raíz canónica del workspace.
- Ruta a archivo abre su directorio padre.
- Ruta a directorio inexistente crea el directorio dentro del sandbox antes de abrirlo.
- Un rechazo del launcher o excepción de proceso devuelve `false` sin revelar rutas fuera del workspace.
- Plataforma sin comando conocido devuelve `false`.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

`ISystemExplorerLauncher` es un contrato Dart puro bajo `core/file_system/domain`. No contiene imports de `dart:io`, Flutter ni paquetes de plataforma. `IPlatformFileGateway` sigue atendiendo selección de archivos y rutas de exportación.

### 4.2 Capa de Infraestructura / Datos

`ProcessSystemExplorerLauncher` implementa el puerto y selecciona comando/argumentos por plataforma. `LocalDiskStudioFileSystemRepository` recibe el puerto por constructor y no toma decisiones de proceso. La raíz de composición conecta la implementación de proceso.

### 4.3 Capa de Presentación

La UI continúa invocando `openInSystemExplorer` a través de los contratos de workspace; no conoce launchers ni comandos de sistema.

## 5. Criterios de Rendimiento y Benchmarking

La apertura sigue siendo asíncrona y se limita a un único proceso detached. No cambia audio, renderizado ni uso de isolates.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Fake launcher verifica delegación y ruta normalizada para raíz, archivo y directorio.
- [ ] Fake que devuelve `false` y fake que lanza excepción validan error/log.
- [ ] Prueba de arquitectura verifica pureza del contrato y ausencia de código de procesos en el repositorio.
- [ ] `flutter analyze --no-pub`, pruebas de sistema de archivos, import graph/Tarjan, `FLUTTER_TEST`, formato y límite LOC.

## 7. Referencias Técnicas

1. `IPlatformFileGateway` en `lib/core/file_system/domain/i_platform_file_gateway.dart`.
2. `LocalDiskStudioFileSystemRepository.openInSystemExplorer()`.
3. `AGENTS.md`, disciplina Clean Architecture y contratos de dominio.
