# Plan de recuperación NDK en CI

- **ID:** PLAN-GLOBAL-CI-2026-NDK
- **Fase:** Global
- **Estado:** En Progreso
- **ADR relacionado:** N/A
- **Documento funcional:** [Especificación](../03_technical_specifications/ci_android_ndk_recovery.md)

## 1. Alcance
Compartir la versión NDK entre Gradle y CI y preparar el paquete antes de construir el APK. No se modifican las funciones de audio.

## 2. Dependencias y tecnologías
Se mantienen Flutter 3.41.9 y las herramientas Android del ejecutor. No se incorporan dependencias de ejecución.

## 3. Ejecución
1. Declarar la versión NDK usada por Gradle.
2. Preparar un script con validación y reintentos limitados.
3. Invocarlo en el job Android.
4. Verificar sintaxis y escenarios de instalación y observar CI.

## 4. Rollback
Revertir el commit sobre la base 4d584f76 si la preparación impide compilaciones válidas.

## 5. Criterios de aceptación
- [ ] Validación de instalación y reintentos comprobados.
- [ ] Análisis de sintaxis correcto.
- [ ] Compilación Android de CI satisfactoria.

## Imagen de macOS
Fijar macos-15 en los jobs existentes y verificar que los benchmarks y la compilación nativa se ejecuten en esa imagen.

El contrato de CI comprueba la etiqueta macOS fijada y la presencia del benchmark.

Se fija macos-15-intel para los controles comunes tras la espera prolongada del pool ARM. Validar los controles y el contrato de CI antes de integrar.

Verificar CMake preinstalado en lugar de ejecutar brew install en el benchmark macOS.
