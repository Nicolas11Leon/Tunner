# Plan TUNER-09: compuerta de ruido adaptativa

- ID: PLAN-F3-TUNER-2026-825
- Fase: 3
- Estado: En Progreso
- ADR: [0338](../04_adrs/0338_adaptive_noise_gate.md)
- Documento funcional: [Especificación](../03_technical_specifications/tuner09_adaptive_gate.md)

## 1. Alcance
Integrar una estimación del piso de ruido en el pipeline de afinación y acordes.
Se conserva la calibración como límite inferior. No se modifica la captura física.

## 2. Dependencias
Dart y Flutter existentes. Sin dependencias nuevas ni cambios de ABI.

## 3. Ejecución
1. Definir la compuerta con tiempos expresados en segundos.
2. Integrarla en el worker y reiniciar su estado al cambiar la calibración.
3. Verificar ruido estacionario, tonos sostenidos, histéresis y cambio de frecuencia.
4. Ejecutar análisis estático y revisar CI.

## 4. Rollback
Revertir el commit de integración y restaurar el umbral de calibración.

## 5. Criterios de aceptación
La compuerta no aprende de tonos confirmados; el umbral responde al ruido
estacionario sin bloquear la interfaz. Pruebas y CI en verde.
