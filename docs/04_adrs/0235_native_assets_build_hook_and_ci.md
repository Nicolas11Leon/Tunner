# ADR 0235: Build Nativo con Native Assets y Hook de Compilación

- **Estado:** `Aceptado`
- **Fecha:** `2026-12-02`
- **Fase Asociada:** `Fase 4`

## Contexto
El proyecto Tunner incluye una biblioteca nativa en C99 (`libtunner_dsp`) para aceleración SIMD de DSP. La gestión anterior basada en scripts manuales y copia de binarios a la raíz del repositorio presentaba problemas de mantenimiento y riesgo de contaminación del entorno de trabajo.

## Decisión
Adoptar el estándar oficial de Dart/Flutter **Native Assets** mediante la creación de un hook de compilación en `hook/build.dart` utilizando `native_assets_cli` y `native_toolchain_c`, asegurando la compilación automatizada para Linux, Android, macOS, iOS y Windows sin requerir binarios en la raíz.

## Consecuencias
- Compilación limpia y nativa integrada en el ciclo de vida de Dart/Flutter.
- Eliminación total de copias de archivos `.so`, `.dll` o `.dylib` en la raíz del repositorio.
- Mayor robustez en la integración continua (CI).
