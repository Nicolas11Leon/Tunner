# Plan TUNER-18: resolución del registro grave

- ID: PLAN-F3-TUNER-2026-826
- Fase: 3
- Estado: En Progreso
- ADR: [0339](../04_adrs/0339_low_register_evidence.md)
- Documento funcional: [Especificación](../03_technical_specifications/tuner18_low_register.md)

## 1. Alcance
Exigir suficiente duración de evidencia antes de confirmar fundamentales graves.
La geometría de ventana existente se conserva.

## 2. Dependencias
Dart y Flutter existentes; sin cambios de ABI.

## 3. Ejecución
1. Derivar la cantidad mínima de muestras por frecuencia estimada.
2. Integrar el criterio antes del bloqueo tonal.
3. Verificar B0 a 44.1, 48 y 96 kHz y regresiones de agudos.
4. Revisar análisis y CI.

## 4. Rollback
Revertir el criterio de evidencia del pipeline.

## 5. Criterios de aceptación
B0 se confirma con la ventana completa y sin errores de octava en señales
sintéticas; regresiones y CI en verde.
