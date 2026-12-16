# Guía técnica para el primer cambio verificado

- **ID del documento:** `DOC-ONBOARDING-2026-018`
- **Estado:** Review
- **Creación y modificación:** 2026-12-11
- **Fase asociada:** Global
- **Responsable:** Mantenedores de Tunner

## Propósito y alcance

Esta guía complementa [CONTRIBUTING.md](../../CONTRIBUTING.md), que ya define cómo reclamar una tarea, crear una rama y enviar un pull request. Aquí se muestra un recorrido local pequeño y verificable, se indica dónde buscar código por capa y se documenta la frontera Dart/FFI/C que existe en el repositorio.

## 1. Preparar un entorno reproducible

La configuración de CI es la referencia del proyecto: Flutter estable `3.41.9`, incluido Dart compatible con `^3.11.5` ([workflow de CI](../../.github/workflows/ci.yml), [restricción SDK](../../pubspec.yaml)). Desde la raíz del checkout:

```bash
flutter --version
flutter doctor -v
flutter pub get --enforce-lockfile
```

`flutter pub get` requiere acceso al registro de paquetes la primera vez o cuando falte alguna dependencia en la caché local. Una vez resueltas, las verificaciones con `--no-pub` usan esas dependencias sin intentar resolverlas de nuevo. Si Flutter informa una versión distinta a la de CI, instala la versión estable del SDK antes de diagnosticar diferencias de compilación.

## 2. Hacer un primer cambio y comprobarlo

Escoge un cambio de alcance acotado o un issue disponible. Antes de editar, revisa sus pruebas cercanas y el contrato de la capa que vas a cambiar. Para un cambio de lógica, modifica una unidad de dominio y su prueba correspondiente; para documentación, valida enlaces y formato del Markdown.

Ejemplo para una contribución al dominio del afinador:

```bash
# Formato de los archivos modificados
dart format --output=none --set-exit-if-changed \
  lib/features/tuner/domain/mcleod_pitch_method.dart \
  test/features/tuner/mcleod_pitch_method_test.dart

# Análisis acotado al módulo y a su prueba
flutter analyze --no-pub \
  lib/features/tuner/domain/mcleod_pitch_method.dart \
  test/features/tuner/mcleod_pitch_method_test.dart

# Prueba de regresión focalizada
flutter test --no-pub test/features/tuner/mcleod_pitch_method_test.dart
```

Los paths de ejemplo existen en el árbol actual. Sustitúyelos por el archivo editado y la prueba pertinente; si el cambio afecta varias capas, analiza y prueba todas las rutas afectadas. Antes del PR, ejecuta la validación completa recomendada por [CONTRIBUTING.md](../../CONTRIBUTING.md) y confirma la base `qa`. En CI se ejecuta `flutter analyze --no-fatal-infos` y la suite se divide en cuatro shards ([workflow de CI](../../.github/workflows/ci.yml)).

Una prueba focalizada confirma el caso que estás desarrollando, pero no sustituye las pruebas de regresión del módulo cuando el cambio altera contratos compartidos. Si el cambio es exclusivamente documental, no es necesario ejecutar Flutter: comprueba los destinos de los enlaces locales y revisa `git diff --check`. El workflow actual excluye `docs/**` y `*.md` con `paths-ignore`, por lo que un PR solo documental no dispara ese CI.

## 3. Mapa del código real

Tunner es un monolito modular organizado principalmente por capacidades en `lib/features/`, con servicios compartidos en `lib/core/` y paquetes Dart internos en `packages/`.

| Ruta | Responsabilidad | Ejemplos existentes |
| --- | --- | --- |
| `lib/features/<feature>/domain/` | Reglas de negocio, modelos y algoritmos que no dependen de widgets ni de dispositivos. | `lib/features/tuner/domain/mcleod_pitch_method.dart`; `lib/features/transcription/domain/` |
| `lib/features/<feature>/data/` | Adaptadores y acceso a datos propios de una capacidad, cuando aplica. | `lib/features/tuner/data/pitch_detector_service.dart` |
| `lib/features/<feature>/presentation/` | Widgets, controladores de UI, view models y composición visual de la capacidad. | `lib/features/tuner/presentation/tuner_screen.dart` |
| `lib/core/` | Infraestructura y abstracciones transversales compartidas. Separa subcapas propias por área. | `lib/core/audio/`, `lib/core/concurrency/`, `lib/core/music_domain/` |
| `lib/mcp/` | Servidor MCP integrado a la aplicación: protocolo, seguridad, IPC y módulos. | `lib/mcp/protocol/`, `lib/mcp/security/`, `lib/mcp/modules/` |
| `packages/tunner_core/` | Primitivas musicales puras reutilizables como paquete Dart. | `packages/tunner_core/lib/pitch_math.dart` |
| `packages/tunner_mcp/` | Núcleo Dart del servidor MCP separado del shell Flutter. | `packages/tunner_mcp/lib/src/protocol/` |
| `native/dsp/` | Biblioteca de DSP en C, compilada como C99 desde su CMakeLists. | `native/dsp/tunner_dsp.c`, `native/dsp/CMakeLists.txt` |
| `native/engine/` | Motor de audio nativo en C11 y dependencias de terceros. | `native/engine/tunner_audio_engine.c`, `native/engine/CMakeLists.txt` |
| `test/` | Pruebas agrupadas por core y por capacidad, además de integración y MCP. | `test/features/tuner/`, `test/core/`, `test/integration/` |

Las fronteras importan: dominio puro no debe depender de Flutter, presentación no debe abrir dispositivos de audio directamente, y dependencias concretas deben entrar mediante contratos e inyección. Sigue el patrón ya presente en el módulo antes de añadir una nueva convención; el detalle normativo está en [AGENTS.md](../../AGENTS.md) y la decisión de monolito modular en [ADR-0004](../../docs/04_adrs/0004_modular_monolith_feature_first_clean_architecture.md).

## 4. C11, DSP nativo y FFI

El puente Dart de DSP de la aplicación se encuentra en [`lib/core/audio/infrastructure/ffi/`](../../lib/core/audio/infrastructure/ffi/). Allí existe una implementación nativa que declara `dart:ffi`, carga la biblioteca y resuelve sus símbolos, junto a un stub para entornos sin `dart:ffi`. El código C expone contratos en encabezados; conserva tipos, ownership, tamaños de buffer y convenciones de error compatibles con las declaraciones Dart.

Hay dos directorios nativos con estándares explícitos diferentes: [`native/dsp/CMakeLists.txt`](../../native/dsp/CMakeLists.txt) fija C99, mientras que [`native/engine/CMakeLists.txt`](../../native/engine/CMakeLists.txt) fija C11. No describas ni cambies ambos como si compartieran un único estándar. Si editas `native/dsp/`, el script disponible es:

```bash
./scripts/build_native_dsp.sh
```

Este comando invoca CMake y crea `build/native/`; necesita un toolchain C y CMake instalados. Ejecútalo si modificaste esa biblioteca o si las pruebas dependen de su artefacto local. Para cambios Dart sin impacto nativo, no hace falta compilar el motor. Revisa también pruebas de contratos FFI si modificas la interfaz exportada.

Para compilar manualmente el motor C11 desde Linux con CMake:

```bash
cmake -S native/engine -B build/native-engine -DCMAKE_BUILD_TYPE=Release
cmake --build build/native-engine --config Release
```

La configuración usa las dependencias y frameworks de la plataforma seleccionada; esta orden no sustituye la integración o empaquetado del motor en Flutter.

## 5. Flujo de integración

Abre un pull request con base `qa`, enlaza el issue correspondiente y resume el cambio y las verificaciones ejecutadas. `main` es la rama de release que el mantenedor promueve desde `qa`; la contribución ordinaria se integra mediante PR a `qa`, según [CONTRIBUTING.md](../../CONTRIBUTING.md). Evita mezclar refactors ajenos al issue y reporta claramente cualquier verificación que no pudiste ejecutar.

## Referencias de trabajo

- [Guía de contribución](../../CONTRIBUTING.md)
- [Constitución técnica](../../AGENTS.md)
- [Protocolo de documentación](../../docs/00_standards/standard_engineering_and_documentation_protocol.md)
- [Plan de esta guía](../03_plans/plan_qa18_contributor_first_change_guide.md)
