# PLAN-F1-TUNER20-2026: Tema de escenario

- Fase: 1
- Estado: En progreso
- ADR: 0359
- Documento funcional: [Especificación](../03_technical_specifications/tuner20_stage_contrast.md)

## 1. Alcance
Añadir un preset de alto contraste seleccionable y un visor de afinación con
tipografía ampliada para escenarios.

## 2. Dependencias
Flutter y persistencia de paletas existentes.

## 3. Ejecución
1. Registrar el preset en el contrato de temas y su catálogo.
2. Ampliar nota, frecuencia y desviación en el afinador esencial.
3. Verificar contraste, selección y análisis.

## 4. Rollback
Revertir el commit del preset y su presentación.

## 5. Aceptación
El tema se selecciona y restaura por ID; el visor conserva su diseño adaptable.
