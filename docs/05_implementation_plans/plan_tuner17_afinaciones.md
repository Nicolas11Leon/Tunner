# PLAN-GLOBAL-TUNER-2026-17 — Catálogo de afinaciones

- Fase: Global
- Estado: En Progreso
- ADR relacionado: N/A; se reutiliza la arquitectura existente.
- Documento base: [Especificación](../03_technical_specifications/tuner17_afinaciones.md)

## 1. Alcance y objetivos
Añadir referencias por cuerda al selector del afinador. Incluye guitarra, bajo, ukelele y cuerdas de orquesta. Se excluye la detección automática de la cuerda.

## 2. Dependencias
Dart y Flutter del proyecto. Se reutiliza el sintetizador local sin dependencias nuevas ni cambios en el procesamiento de audio.

## 3. Ejecución
1. Definir catálogo MIDI y validar alturas con pruebas.
2. Reutilizar la reproducción de notas del afinador.
3. Añadir selector accesible y detener reproducción al cerrarlo.
4. Ejecutar análisis y pruebas del catálogo y del selector.

## 4. Rollback
Revertir el commit del catálogo y su selector; base: fb7ee354.

## 5. Aceptación
Catálogo verificable, referencias locales con diapasón configurable, pruebas y análisis sin errores.
