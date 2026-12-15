# Plan NOTATION-07: cursor de reproducción

- ID: PLAN-F3-NOTATION-2026-827
- Fase: 3
- Estado: En Progreso
- ADR: [0340](../04_adrs/0340_score_cursor_paint.md)
- Documento funcional: [Especificación](../03_technical_specifications/notation07_smooth_cursor.md)

## 1. Alcance
Corregir la posición del cursor para PPQ 960 y dibujarlo en una capa separada.
Se conserva la lógica de reproducción y edición.

## 2. Dependencias
Flutter y Dart existentes. Se usa el ticker de Flutter.

## 3. Ejecución
1. Exponer la posición fraccional del reloj de reproducción.
2. Pasar la resolución del compás a las capas estática y dinámica.
3. Actualizar solo la capa dinámica en cada frame.
4. Verificar geometría, pausa, reproducción y regresiones.

## 4. Rollback
Revertir la integración del ticker y restaurar el cursor por ticks enteros.

## 5. Criterios de aceptación
El cursor sigue el tiempo del transporte y no invalida el dibujo estático.
