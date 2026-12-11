# PLAN-GLOBAL-PEDAGOGY-2026-06: Restauración de mezcla Minus-One

- Fase: Global
- Estado: En progreso
- ADR: N/A, sin cambio de arquitectura ni dependencias
- Documento base: [Especificación](../03_technical_specifications/pedagogy_06_restauracion_minus_one.md)

## 1. Alcance
Conservar y restaurar mute y volumen del canal seleccionado durante la sesión; mantener el resto de la mezcla. Excluye modificar el motor de audio o verificar salida física.

## 2. Dependencias y tecnologías
Flutter/Dart existentes; sin dependencias nuevas ni FFI. El estado es constante por sesión.

## 3. Ejecución
1. Capturar estado previo al activar o cambiar de pista.
2. Restaurar únicamente volumen y mute al abandonar la pista.
3. Probar sesiones y regresiones existentes, y ejecutar análisis estático.

## 4. Rollback
Revertir el commit basado en 4ce967ee9e385bec30f0851d17cd65dcb9ed114f.

## 5. Aceptación
Restauración comprobada para estados previos variados y sin afectar otras pistas; revisión del mantenedor antes de merge. Esta corrección no prueba por sí sola la salida real del motor.
