# Plan DJ-05
- **ID:** PLAN-F2-DJ-2026-671
- **Título:** Auto-Loop y Loop Roll
- **Fase:** Fase 2
- **Estado:** En Progreso
- **ADR:** [0334](../04_adrs/0334_dj_loop_regions.md)
- **Documento funcional:** [DJ-05](../03_technical_specifications/dj05_loop_roll.md)

## 1. Alcance
Ampliar los tamaños a 1/32 de beat hasta 32 compases de cuatro beats. Añadir pulsación y liberación de Loop Roll. Implementar regiones en el motor local y conservar el modo alternativo por canal.
## 2. Dependencias
Dart, Flutter y C11 existentes. El motor nativo requiere límites expresados en frames. El procesamiento de archivos se mantiene en su hilo de decodificación.
## 3. Ejecución
1. [ ] Definir tamaños y límites de región.
2. [ ] Integrar regiones en audio nativo y adaptador.
3. [ ] Conectar controles momentáneos y restauración.
4. [ ] Validar pruebas, análisis y CI.
## 4. Rollback
Revertir el PR completo desde la base e4140d7b.
## 5. Aceptación
- [ ] Región sincronizada con cuadrícula y límites de pista.
- [ ] Al liberar el roll se recupera la línea temporal.
- [ ] CI y regresiones aprobados.
