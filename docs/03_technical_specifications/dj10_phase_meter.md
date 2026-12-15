# Indicador de fase entre decks
- **ID del Documento:** DOC-DJ-2026-677
- **Título Oficial:** Indicador de fase del HUD
- **Estado:** Review
- **Fecha de Creación:** 2026-12-15
- **Última Modificación:** 2026-12-15
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Equipo Tunner

## 1. Resumen ejecutivo
El indicador ayuda a identificar qué deck adelanta el pulso y cuánto debe ajustarse para alinearlo.

## 2. Contexto y fundamento
La fase de cada deck es la parte fraccionaria de (t − origen) / período. La diferencia B − A se envuelve al intervalo de −0,5 a 0,5 pulsos. Su equivalente temporal se calcula usando el período audible de B, igual a 60000 / (BPM × velocidad). Un valor positivo indica que B está adelantado en fase.

## 3. Especificación funcional
- REQ-01 muestra dirección y desfase en milisegundos en el HUD central.
- REQ-02 indica alineación dentro de 0,08 pulsos.
- REQ-03 indica indisponibilidad si falta una cuadrícula válida o algún deck está detenido.

## 4. Diseño técnico
El cálculo puro reside en el dominio. El pintor consume el resultado de los decks y utiliza la caché de texto existente. No se modifica la ruta de audio.

## 5. Rendimiento
Cálculo constante por frame. La tolerancia visual de 0,08 pulsos equivale a 40 ms a 120 BPM y velocidad normal.

## 6. Pruebas y validación
- [x] Probar signos, envoltura, velocidades y datos inválidos.
- [ ] Verificar pintura, análisis y CI.

## 7. Referencias
[ADR-0331](../04_adrs/0331_dj_phase_meter.md) y [UC-818](../02_use_cases/818_uc_dj10_phase.md).
