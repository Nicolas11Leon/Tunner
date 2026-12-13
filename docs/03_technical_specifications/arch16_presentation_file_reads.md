# DOC-ARCH-16: lecturas de archivos locales desde presentación

- **Estado:** Draft
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 1
- **Autor / Revisor Principal:** Tunner maintainers

## 1. Resumen ejecutivo

Tres puntos de presentación de DJ/SoundFont leen rutas locales usando `dart:io`. Esto acopla widgets/controladores al sistema operativo y produce comportamientos distintos entre plataformas. La presentación debe solicitar bytes al gateway de dominio existente.

## 2. Contexto y alcance

La importación SoundFont ya recibe `IPlatformFileGateway`; el dominio expone `IStudioFileBytesReader.readFileBytes`. Los controladores DJ disponen del mismo gateway y también consultan `StudioFileSystemRepository` para rutas internas del workspace.

El alcance comprende el fallback de ruta en `DjVmTrackLoaderController`, la lectura desde drag-and-drop en `DjDeckPayloadLoader` y el selector `InstrumentSoundFontSelectorModal`. Los adaptadores de `data/` e `infrastructure/` conservan `dart:io`.

## 3. Requisitos funcionales

- **REQ-01:** rutas relativas del workspace continúan resolviéndose mediante `StudioFileSystemRepository`.
- **REQ-02:** una ruta local externa se lee mediante `IStudioFileBytesReader` cuando el gateway lo implementa.
- **REQ-03:** bytes adjuntos al payload o selector tienen prioridad y no se leen dos veces.
- **REQ-04:** gateway sin capacidad, lectura nula o vacía mantiene el fallback actual; el selector SF2 informa que no pudo cargar el archivo.
- **REQ-05:** presentación no importa `dart:io` ni instancia `File`.

## 4. Diseño técnico y arquitectura

Widgets/controladores dependen de contratos de dominio. `PlatformFileGateway`/`PosixFileGateway` implementan la lectura de bytes en infraestructura. No se crea otro puerto ni se relaja el sandbox de `StudioFileSystemRepository`.

## 5. Rendimiento y seguridad

La lectura sucede al importar un archivo y no en callbacks de audio. El gateway es responsable de las rutas legibles por plataforma; rutas relativas del workspace permanecen confinadas por el repositorio existente. La UI procesa el mismo buffer que recibía del lector directo.

## 6. Validación

- El escaneo de `features/**/presentation` no encuentra imports de `dart:io`, instancias `File`/`Directory` ni llamadas de lectura/escritura directa.
- Fakes cubren ruta DJ path-only con bytes y sin bytes, lectura SoundFont por gateway, lectura vacía y gateway sin capacidad de lectura; no usan filesystem real.
- Las suites focalizadas DJ/SF2 pasan (20 tests); `dart analyze --fatal-infos` sobre los dos tests modificados y `git diff --check` pasan.
- La actualización espera CI remoto, import graph/Tarjan y cobertura completa sobre el nuevo commit.

## 7. Referencias

1. [ADR-0301](../04_adrs/0301_presentation_file_reads_via_gateway.md)
2. [AGENTS.md](../../AGENTS.md)
