# PLAN-F1-DJ07-2026-01: Faders de stems

## Metadatos
- Fase: Fase 1
- Estado: En Progreso
- ADR: N/A; se amplía el estado existente.
- Documento funcional: docs/03_technical_specifications/dj07_stem_faders.md

## 1. Alcance
Conectar ganancia y mute de cada stem con el mezclador de cada deck. Incluye dominio, controlador y faders. Excluye cambios al algoritmo de separación.

## 2. Tecnologías
Dart y Flutter existentes, sin dependencias nuevas.

## 3. Ejecución
- [ ] Validar y actualizar ganancias en el estado del deck.
- [ ] Conectar los faders de ambos decks.
- [ ] Verificar mezcla, independencia y controles.

## 4. Rollback
Revertir el commit sobre 594c97e1.

## 5. Aceptación
- [ ] Ganancia y mute independientes en los cuatro stems de ambos decks.
- [ ] Análisis, pruebas y CI en verde.
