# Especificación ARCH-06: Etapas del motor OMR

## Metadatos del Documento
- **ID:** DOC-OMR-2026-06
- **Estado:** Draft
- **Creación / modificación:** 2026-12-11
- **Fase:** Global
- **Autor:** Codex

## 1. Resumen ejecutivo
La separación del motor facilita verificar las etapas de interpretación de partituras sin alterar el comportamiento de importación.

## 2. Contexto y fundamento
El motor actual combina transformaciones geométricas y musicales. Se preservan los cálculos y tolerancias existentes; esta reorganización no introduce una hipótesis musical nueva.

## 3. Especificación funcional
- REQ-01: preservar las firmas y tipos públicos del motor.
- REQ-02: conservar salidas y errores para entradas equivalentes.
- REQ-03: ejecutar las etapas localmente con datos de entrada explícitos.
Las entradas vacías y los pentagramas inválidos deben conservar su comportamiento previo.

## 4. Diseño técnico
El dominio agrupa modelos y etapas puras de detección, reconocimiento y reconstrucción; la fachada coordina las etapas. No se modifica infraestructura ni presentación.

## 5. Rendimiento
La complejidad y las asignaciones existentes deben mantenerse; el cambio no afecta al bucle de audio ni introduce operaciones de espera.

## 6. Pruebas y validación
Ejecutar los tests vectoriales, raster y de importación PDF, además del análisis estático y la comprobación de longitud por archivo. La paridad se evalúa con el corpus existente.

## 7. Referencias
- [ADR 0024](../04_adrs/0024_pdf_sheet_music_importer_and_vector_omr_engine.md)
- [Bibliotecas Dart](https://dart.dev/language/libraries)

La fachada conserva las clases públicas mediante la exportación de `omr_models.dart`. La detección vectorial de pentagramas y los reconocedores de clave, cabecera, dígitos y bitmap reciben datos explícitos; `OmrNoteReconstructor` y `OmrRhythmReconstructor` reconstruyen las notas y sus duraciones. Los tipos internos de componentes raster y alteraciones se comparten solamente entre las bibliotecas de implementación.

Validación de la extracción: 22 pruebas de regresión OMR y 15 pruebas de arquitectura aprobadas; `flutter analyze --no-pub` sin incidencias. El motor contiene 613 líneas y el mayor módulo extraído contiene 546. No se ha realizado un benchmark de rendimiento: se conservan los algoritmos y no se afirma una mejora cuantificada.
