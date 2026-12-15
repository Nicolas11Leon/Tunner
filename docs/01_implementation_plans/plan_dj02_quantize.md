# Plan DJ-02
- **ID del Plan:** PLAN-F2-DJ-2026-668
- **Título de la Implementación:** Cuantización de Hot Cues y loops
- **Fase del Proyecto:** Fase 2
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0330](../04_adrs/0330_dj_quantize.md)
- **Documento Funcional Base:** [DJ-02](../03_technical_specifications/dj02_quantize.md)

## 1. Alcance y objetivos
Añadir un modo de cuantización independiente por deck para ajustar posiciones de cues y comienzos de loops a la cuadrícula más cercana. Excluir la programación de lanzamientos futuros y los mapas de tempo variable.

## 2. Dependencias
Dart y Flutter existentes. Sin dependencias nativas nuevas ni trabajo en el callback de audio.

## 3. Ejecución
1. [x] Implementar la búsqueda de pulso válido y pruebas de límites.
2. [x] Integrar cues y loops en el estado de cada deck.
3. [x] Exponer el modo en la interfaz y sincronizar los seeks del reproductor.
4. [ ] Ejecutar análisis, pruebas y CI.

## 4. Rollback
Revertir la PR sobre la base integrada de #669. El modo se inicia desactivado.

## 5. Aceptación
- [x] Cues y loops se ajustan al pulso válido más cercano con origen editable.
- [x] El modo desactivado conserva el comportamiento libre.
- [ ] Pruebas de límites, interfaz, arquitectura y CI aprobadas.
