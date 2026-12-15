# Plan de procesamiento vocal en isolate

- ID: PLAN-GLOBAL-MODULAR-2026-11
- Fase: Fase 4
- Estado: En Progreso
- ADR: docs/04_adrs/0345_live_psola_worker.md
- Documento funcional: ../03_technical_specifications/modular11_live_psola.md

## 1. Alcance
Mover la resíntesis de bloques del rack al worker y gestionar su ciclo de vida.

## 2. Dependencias
Dart Isolate y DSP existente, sin paquetes nuevos.

## 3. Ejecución
1. Definir mensajería y estado del procesador.
2. Conectar el rack y liberar workers al retirar módulos.
3. Validar configuración, saturación, cierre y regresiones.

## 4. Rollback
Revertir el cambio del worker y su integración en el rack.

## 5. Aceptación
Análisis y pruebas correctos, memoria acotada y CI aprobado.
