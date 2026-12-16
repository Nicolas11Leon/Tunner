# PLAN-GLOBAL-DJ-2026-872 — Saltos de pulso

- Fase: Global
- Estado: Aprobado
- ADR: N/A; se conservan los contratos y la arquitectura.
- Documento funcional: [Especificación](../03_technical_specifications/dj08_beat_jump.md)

## 1. Alcance y objetivos
Completar los controles de ambos decks y corregir el cálculo en tiempo de pista. Se mantienen las acciones existentes de cuatro pulsos.

## 2. Dependencias
Dart y Flutter del proyecto; se reutilizan la rejilla y el reproductor. Sin dependencias nuevas.

## 3. Ejecución
1. Validar entradas y calcular destinos en tiempo de pista.
2. Aplicar cuantización y conservar la posición Slip.
3. Incorporar selección y botones por deck.
4. Verificar cálculos, controles y regresiones.

## 4. Rollback
Revertir el commit del cambio sobre la base previa y restaurar los botones de cuatro pulsos.

## 5. Aceptación
- [ ] Análisis sin incidencias.
- [ ] Pruebas de dominio y controles correctas.
- [ ] CI de plataformas y regresión en verde.
- [ ] Documentación y caso de uso incluidos.
