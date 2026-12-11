# Plan de Implementación: TUNER-11 Lectura dual de notas transpositoras

- **ID del Plan:** `PLAN-TUNER-11-2026-001`
- **Título de la Implementación:** Mostrar nota escrita y de concierto en el afinador
- **Fase del Proyecto:** Fase 2
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; se reutiliza `InstrumentTranspositionService` y el estado del afinador existente.
- **Documento Funcional Base:** [DOC-TUNER-2026-011](../03_technical_specifications/DOC_TUNER_11_notas_escrita_concierto.md)

## 1. Alcance y Objetivos de la Implementación
### 1.1 Objetivo Primario
Mostrar simultáneamente la nota escrita del instrumento y la nota de concierto detectada para instrumentos en Si bemol, Mi bemol, Fa y Sol.
### 1.2 Límites del Alcance
- **Incluido:** lectura persistente profesional, reutilización del servicio de dominio, pruebas para los cuatro tonos.
- **Excluido:** cambiar afinación acústica, transponer audio/partituras o agregar perfiles.

## 2. Análisis de Dependencias y Tecnologías
Sin cambios de SDK/dependencias. No introduce dependencias nativas ni agrega trabajo al DSP.

## 3. Plan Paso a Paso de Ejecución
- [x] Inspeccionar el servicio de transposición, perfiles e integración actual.
- [x] Mantener conversión existente con semitonos documentados.
- [x] Mostrar ambas lecturas en la barra persistente profesional.
- [x] Cubrir Bb, Eb, F y G con notas detectadas de concierto.
- [x] Ejecutar pruebas focalizadas y análisis estático.

## 4. Estrategia de Rollback
Revertir el commit del cambio de presentación y su cobertura de prueba. El DSP y el modelo no cambian.

## 5. Criterios de Aceptación
- [x] Bb (-2), Eb (-9), F (-7) y G (-5) muestran notas escrita y de concierto coherentes.
- [x] Los perfiles no transpositores conservan la lectura existente.
- [x] Pruebas focalizadas y análisis estático pasan.
- [x] Documentación funcional y caso de uso actualizados.
