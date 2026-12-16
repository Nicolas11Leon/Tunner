# Plan DJ-18
- **ID del Plan:** PLAN-F2-DJ-2026-683
- **Título:** Zoom continuo de formas de onda paralelas
- **Fase:** Fase 2
- **Estado:** En Progreso
- **ADR:** [0333](../04_adrs/0333_dj_waveform_zoom.md)
- **Documento funcional:** [DJ-18](../03_technical_specifications/dj18_waveform_zoom.md)

## 1. Alcance
Añadir zoom de 1x a 16x centrado en el cabezal y reutilizar bins visuales calculados. Mantener ambos decks, cuadrícula, bucles y fase. Queda fuera la modificación del análisis de audio.
## 2. Dependencias
Flutter y Dart existentes. Sin nuevas dependencias ni cambios en el motor de audio.
## 3. Ejecución
1. [ ] Definir ventana temporal y caché de bins por niveles.
2. [ ] Integrar zoom en las vistas y aislar repintados.
3. [ ] Probar ventanas, reutilización y controles.
4. [ ] Ejecutar análisis, pruebas y CI.
## 4. Rollback
Revertir el commit de DJ-18. El punto de partida es b18ae986.
## 5. Aceptación
- [x] Zoom continuo 1x–16x con alineación temporal.
- [x] Caché reutilizada al avanzar el cabezal.
- [ ] Análisis y pruebas aprobados.
