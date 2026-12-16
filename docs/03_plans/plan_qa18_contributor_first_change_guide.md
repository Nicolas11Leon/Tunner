# Plan QA-18: primer cambio verificado y mapa de arquitectura

- **ID:** `PLAN-GLOBAL-ONBOARDING-2026-018`
- **Estado:** Completado
- **Fase:** Global
- **ADR:** N/A; la guía resume la arquitectura vigente.
- **Documento funcional:** [Guía técnica para el primer cambio verificado](../06_guides/primer_cambio_verificado_y_mapa_arquitectura.md)

## 1. Alcance y objetivo

Crear una guía complementaria a `CONTRIBUTING.md` que ayude a una persona nueva a localizar una capacidad real, ejecutar una verificación local acotada y comprender las fronteras del código Dart/FFI/C sin repetir el proceso general de contribución.

Incluye comandos reproducibles a partir de archivos existentes, mapa de módulos, estándares C diferenciados y referencias a las reglas canónicas. No modifica código de producto ni reemplaza `CONTRIBUTING.md` o `AGENTS.md`.

## 2. Dependencias y riesgos

No añade dependencias. Los ejemplos se basan en la versión Flutter usada por CI (`3.41.9`), la restricción Dart de `pubspec.yaml`, las rutas observadas en `qa` y los estándares declarados por cada CMakeLists.

El principal riesgo es la deriva del árbol o los comandos. Se mitiga enlazando rutas reales y verificándolas contra la revisión base del PR.

## 3. Ejecución y validación

1. Leer `CONTRIBUTING.md`, `AGENTS.md`, las plantillas canónicas y el protocolo de documentación.
2. Inspeccionar el árbol Flutter, los paquetes internos, los bridges FFI, los CMakeLists y los comandos de CI.
3. Redactar guía complementaria y este plan.
4. Verificar que todos los enlaces relativos resuelven, que los archivos de ejemplo existen, que los comandos esenciales están disponibles y que el diff no contiene errores de whitespace.

## 4. Reversión

Revertir el commit que añade la guía y este plan. No hay cambios de runtime ni datos que migrar.

## 5. Criterios de aceptación

- La guía complementa CONTRIBUTING.md y contiene pasos prácticos para el primer cambio y su verificación local.
- El mapa refleja las rutas reales y distingue DSP C99 de engine C11.
- Los enlaces internos resuelven y los archivos de ejemplo existen.
- El PR se dirige a `qa` y cierra el issue #827.
