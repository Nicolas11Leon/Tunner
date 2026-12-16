# DOC-QA-DSP05-2026-01 — Comparación del benchmark DSP-05

- Estado: Review
- Fecha de creación y modificación: 2026-12-15
- Fase: Global
- Autor / revisor: Mantenedor de Tunner

## 1. Resumen ejecutivo
El benchmark AOT compara cinco rondas alternadas. Las diferencias de frecuencia y
planificación del runner pueden producir diferencias de tiempo aun con el mismo
código FFT. Se conserva el informe de todas las métricas.

## 2. Contexto y fundamento
La mediana de cinco percentiles 50 mostró diferencias de 135 a 195 µs en macOS
con un motor idéntico. El motor solo importa bibliotecas del SDK. La igualdad
exacta del archivo y la ausencia de dependencias externas permiten identificar
este caso sin inferir equivalencia entre algoritmos distintos.

## 3. Requisitos
El costo FFT bloquea cuando cambia el motor o incorpora dependencias. Cuando
el archivo es idéntico y autocontenido se informa como diagnóstico. El costo
del worker y la CPU del proceso siguen bloqueando con los límites vigentes.
Los archivos ausentes o no reconocidos se evalúan con el criterio normal.

## 4. Diseño técnico
El workflow compara el motor de base y head. El comparador recibe el resultado
de esa verificación y conserva el reporte de tiempos de ambos.

## 5. Rendimiento
Se mantienen cinco rondas y los límites de 20% y 10 µs para métricas bloqueantes.

## 6. Validación
Pruebas del comparador cubren cambios de FFT y regresiones del worker y CPU.

## 7. Referencias
Workflow .github/workflows/ci.yml y tool/compare_dsp05_benchmarks.py.
