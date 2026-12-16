# PLAN-GLOBAL-PEDAGOGY-2026-13: Validación de notas importadas

- Fase: Global
- Estado: En progreso, alcance parcial
- ADR: N/A, sin cambios de arquitectura ni dependencias
- Documento base: [Especificación](../03_technical_specifications/pedagogy_13_importacion_veraz.md)

## 1. Alcance
Evitar lecciones ficticias y truncadas desde metadatos de partitura. No se implementa el parser o la carga de archivos MusicXML/MXL, por lo que #773 permanece abierto.

## 2. Dependencias y tecnologías
Contratos Dart y Flutter existentes; sin nuevas bibliotecas o FFI.

## 3. Ejecución
1. Validar antes de iniciar sesión; rechazar datos ausentes o inválidos.
2. Preservar la secuencia completa de notas explícitas.
3. Probar casos positivos y de error mediante el router y ejecutar análisis.

## 4. Rollback
Revertir el commit basado en 4ce967ee9e385bec30f0851d17cd65dcb9ed114f.

## 5. Aceptación
No se crea una lección ficticia; las notas verificadas no se truncan. La lectura de MusicXML y la validación de variantes quedan pendientes antes de cerrar el issue.
