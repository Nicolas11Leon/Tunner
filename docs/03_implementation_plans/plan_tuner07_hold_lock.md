# PLAN-F1-TUNER07-2026-01: Confirmación de estabilidad tonal

## Metadatos del Plan
- Fase: Fase 1
- Estado: En Progreso
- ADR: N/A; se conserva la arquitectura existente.
- Documento funcional: docs/03_technical_specifications/tuner07_hold_lock.md

## 1. Alcance y Objetivos
### 1.1 Objetivo
Mostrar confirmación cuando la misma nota permanece dentro de ±1 cent durante más de 600 ms.
### 1.2 Límites
Incluye detector temporal, publicación de estado e indicador en el afinador. Excluye cambios al estimador DSP y al sonido.

## 2. Dependencias y Tecnologías
Dart y Flutter existentes. Reloj monotónico local; sin dependencias nuevas ni trabajo en el hilo de audio.

## 3. Ejecución
- [x] Dominio: detector determinista con reinicio por nota, error o silencio.
- [x] Infraestructura: observar eventos reales de tono en el controlador.
- [x] Presentación: publicar y mostrar la confirmación.
- [ ] QA: pruebas de límites, reinicio e indicador; análisis y CI.

## 4. Rollback
Restaurar el commit base 7e80af21 y retirar el indicador y el estado publicado.

## 5. Criterios de Aceptación
- [ ] Confirmación solo después de 600 ms continuos dentro de ±1 cent.
- [ ] Reinicio al cambiar de nota, perder señal o superar la tolerancia.
- [ ] Pruebas y CI en verde; integración en qa.
