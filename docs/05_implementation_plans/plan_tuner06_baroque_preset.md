# PLAN-GLOBAL-TUNER06-2026-001 — Preset barroco

- Fase: Fase 4
- Estado: En progreso
- ADR: N/A; reutiliza el controlador.
- Documento: [Especificación](../03_technical_specifications/tuner06_baroque_preset.md)

## 1. Alcance
Añadir 415 Hz al selector de referencia y comprobar su selección.

## 2. Dependencias
Flutter y Dart del proyecto. Sin dependencias nuevas.

## 3. Ejecución
1. Reutilizar el contrato de referencia del dominio.
2. Añadir la opción en presentación.
3. Verificar selección y ejecutar pruebas.

## 4. Rollback
Revertir el commit del preset y sus pruebas.

## 5. Aceptación
- [ ] Preset visible y seleccionable.
- [ ] Análisis y pruebas en verde.
