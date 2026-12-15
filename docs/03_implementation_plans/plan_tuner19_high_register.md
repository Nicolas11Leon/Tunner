# PLAN-F1-TUNER19-2026: Regresión de registro agudo

- Fase: 1
- Estado: En progreso
- ADR: [0211](../04_adrs/0211_acoustic_and_musical_truth_corpus_ci_gate.md)
- Documento funcional: [Especificación](../03_technical_specifications/tuner19_high_register.md)

## 1. Alcance
Verificar la detección por encima de 2 kHz hasta C8. Se mantiene el algoritmo
espectral existente; se añaden pruebas focalizadas por nota y frecuencia de muestreo.

## 2. Dependencias
Dart y Flutter existentes.

## 3. Ejecución
1. Revisar el estimador y las pruebas existentes.
2. Ejecutar una matriz de señales puras y armónicas.
3. Revisar análisis y CI.

## 4. Rollback
Revertir las pruebas y documentación de esta entrega.

## 5. Aceptación
Cero errores de octava y desviación inferior a 3 cents en la matriz.
