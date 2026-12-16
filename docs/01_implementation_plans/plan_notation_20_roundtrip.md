# Plan NOTATION-20: ida y vuelta MusicXML

- **ID:** PLAN-FASE3-NOTATION-2026-713; **Fase:** 3; **Estado:** En progreso.
- **ADR:** N/A, sin cambio de arquitectura previsto.
- **Documento funcional:** [Especificación](../03_technical_specifications/notation_20_roundtrip.md).

## 1. Alcance y objetivos
Ejecutar los casos del corpus MusicXML y corregir pérdidas verificadas entre importación, modelo y exportación. Los casos MIDI y ABC comparten archivo pero no pertenecen al trayecto MusicXML solicitado; se evaluará expresamente su estado antes de declarar completo el issue.

## 2. Dependencias y tecnología
SDK Flutter y paquetes existentes; sin nuevas dependencias ni FFI. El procesamiento es fuera del hilo de audio.

## 3. Ejecución
1. Diagnosticar casos omitidos ejecutándolos sin skips en un archivo temporal.
2. Corregir importación, modelo y exportación según fallos demostrados.
3. Activar casos reparados con aserciones semánticas y verificar regresiones y análisis.
4. Revisar MIDI y ABC antes de determinar el alcance real de los skips del archivo.

## 4. Rollback
Base `4ce967ee9e385bec30f0851d17cd65dcb9ed114f`; revertir commit de la funcionalidad.

## 5. Aceptación
Cada caso habilitado preserva semántica en ambas pasadas, pruebas de regresión y análisis satisfactorios; aprobación del mantenedor antes del merge.

## 6. Estado parcial
Diagnóstico ejecutado; se activaron 22 casos previamente omitidos y se corrigió la conversión de unidades del comparador. Persisten 26 skips; no se considera cumplido el criterio de cierre del issue. Los cambios pendientes se enumeran en la especificación técnica.
