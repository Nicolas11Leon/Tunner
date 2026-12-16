# PLAN-GLOBAL-DSP19-2026-869 — Benchmark nativo

- Fase: Fase 4
- Estado: En Progreso
- ADR: N/A; herramienta de medición sin cambios al motor.
- Documento funcional: ../03_technical_specifications/dsp19_native_benchmark.md

## 1. Alcance
Medir CPU por bloque en el secuenciador y operaciones DSP existentes. Excluye la latencia del hardware.

## 2. Dependencias
Compilador C11 y biblioteca matemática del sistema. No se añaden dependencias de ejecución.

## 3. Ejecución
1. Definir cargas y fórmula de presupuesto.
2. Compilar el ejecutable contra las fuentes nativas.
3. Ejecutar en CI y publicar resultados.
4. Validar el código de salida y las pruebas del proyecto.

## 4. Rollback
Revertir el commit del benchmark y su paso de CI. Base: b288fd92.

## 5. Aceptación
- [ ] Dos cargas reproducibles y cinco rondas.
- [ ] Mediana por debajo del 5% o fallo de CI.
- [ ] Documentación y controles de CI revisados.
