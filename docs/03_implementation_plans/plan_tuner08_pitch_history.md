# PLAN-F1-TUNER08-2026-01: Historial de desviación tonal

## Metadatos
- Fase: Fase 1
- Estado: En Progreso
- ADR: N/A; se conserva la arquitectura.
- Documento funcional: docs/03_technical_specifications/tuner08_pitch_history.md

## 1. Alcance
Mostrar la evolución temporal de cents con ventana configurable. Incluye almacenamiento acotado y gráfica en el afinador. Excluye exportación y análisis offline.

## 2. Tecnologías
Dart y Flutter existentes; reloj monotónico y pintura local.

## 3. Ejecución
- [ ] Implementar historial con memoria acotada.
- [ ] Dibujar señal, silencios y cambios de nota.
- [ ] Incorporar ajuste de ventana y pruebas.

## 4. Rollback
Revertir el commit de esta rama sobre la base 2bcbc700.

## 5. Aceptación
- [ ] Ventana ajustable y gráfica temporal con límites visibles.
- [ ] Pruebas, análisis y CI correctos.
