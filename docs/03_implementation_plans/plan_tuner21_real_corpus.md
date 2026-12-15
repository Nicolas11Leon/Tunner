# PLAN-F1-TUNER21-2026-01: Corpus acústico real

## Metadatos
- Fase: Fase 1
- Estado: En Progreso
- ADR: 0211
- Documento funcional: docs/03_technical_specifications/tuner21_real_corpus.md

## 1. Alcance
Añadir grabaciones CC0 de instrumentos al corpus y revisar los casos sintéticos omitidos.

## 2. Tecnologías
Dart y Flutter existentes. La preparación de muestras usa Python y SciPy fuera de CI.

## 3. Ejecución
- [ ] Fijar fuente, licencia, transformación y referencias.
- [ ] Incorporar muestras y pruebas deterministas.
- [ ] Ejecutar el corpus sin omisiones y corregir defectos verificables.

## 4. Rollback
Revertir los commits del corpus sobre ad2317e4.

## 5. Aceptación
- [ ] Las muestras reales tienen procedencia y referencia verificable.
- [ ] Corpus y análisis pasan sin skips; CI en verde.

## 6. Ajuste por verificación de CI
Separar los cálculos NSDF y el refinamiento espectral en partes de la misma biblioteca para cumplir el límite de 700 líneas. Conservar la API pública. Para tonos con ruido y alta claridad se ajusta la energía de una senoide con componente DC y pesos Hann; una segunda iteración en graves reduce el sesgo de interpolación.
