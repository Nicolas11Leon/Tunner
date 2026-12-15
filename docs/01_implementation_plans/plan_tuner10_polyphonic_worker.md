# Plan TUNER-10: análisis polifónico en el worker

- ID: PLAN-F3-TUNER10-2026-824
- Fase: 3
- Estado: En progreso
- ADR: [0337](../04_adrs/0337_tuner_polyphonic_worker.md)
- Documento funcional: [TUNER-10](../03_technical_specifications/tuner10_polyphonic_worker.md)

## 1. Alcance

Mantener FFT, croma y reconocimiento en el isolate DSP persistente. Reducir los cálculos repetidos del tamiz armónico mediante tablas reutilizables.

## 2. Dependencias

Se utilizan los motores Dart y FFI existentes. No se añaden dependencias.

## 3. Ejecución

1. Identificar las rutas de ejecución y los parámetros de afinación.
2. Cachear frecuencias e índices armónicos por referencia y frecuencia de muestreo.
3. Verificar resultados y cambios de configuración mediante pruebas.
4. Ejecutar análisis y CI.

## 4. Reversión

Revertir la optimización sobre la base d897dbdd. El servicio conserva su worker DSP.

## 5. Aceptación

- [ ] FFT y croma se ejecutan en el isolate del servicio.
- [ ] Las notas y acordes se conservan al cambiar afinación y frecuencia de muestreo.
- [ ] Análisis y CI aprobados.
