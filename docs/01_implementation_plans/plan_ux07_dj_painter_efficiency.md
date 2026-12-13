# Plan UX-07: Repaint selectivo y layout tipográfico acotado en la consola DJ

## Metadatos del Plan

- **ID del Plan:** `PLAN-UX-2026-792`
- **Título de la Implementación:** Aislar repaints y reutilizar layout de texto en painters DJ
- **Fase del Proyecto:** Global, presentación de la consola DJ
- **Estado:** Propuesto
- **ADR Relacionado:** [ADR-0304](../04_adrs/0304_bounded_dj_painter_text_cache.md)
- **Documento Funcional Base:** [Especificación UX-07](../03_technical_specifications/ux07_dj_painter_efficiency.md)

## 1. Alcance y Objetivos

### 1.1 Objetivo Primario

Reducir layouts tipográficos repetidos y repaints de canvas no necesarios sin retrasar cambios de controles o telemetría, ni modificar la geometría visual de la consola DJ.

### 1.2 Límites del Alcance

- **Incluido:** `DjHardwareConsolePainter`, `DjParallelWaveformPainter`, `_JogWheelPainter`, sus seis call sites, un cache LRU de layouts con propiedad de ciclo de vida por widget, invalidación por estado visible y los dos límites de repaint faltantes (pro y split).
- **Excluido:** frecuencia de telemetría, lógica de audio/DSP, diseño visual, otros módulos de la aplicación y cambios de dependencias.

## 2. Dependencias y Tecnologías

- Flutter/Dart estable fijado por el proyecto; sin dependencias nuevas.
- No agrega FFI ni Isolates. No cambia el callback de audio.
- `TextPainter` se conserva únicamente en el isolate UI, con capacidad acotada de 64 layouts por canvas y liberación explícita en eviction y `State.dispose`.
- `RepaintBoundary` se coloca en seams donde canvas y subtree externo se actualizan con ritmos distintos; no se duplica en ubicaciones ya aisladas.

## 3. Plan Paso a Paso

### Paso 1: Presentación y estado observable
- [ ] Crear `DjCachedCustomPaint` y `DjTextLayoutCache`; clave por texto, estilo y dirección; LRU con eviction y `dispose` determinista.
- [ ] Sustituir callback mutable de controles por snapshot inmutable en el painter de hardware.
- [ ] Hacer que `shouldRepaint` de los tres painters compare todas las entradas que afectan el dibujo.

### Paso 2: Ubicación de canvas
- [ ] Pasar el cache propietario a las instancias de hardware, waveform y jog wheel.
- [ ] Añadir `RepaintBoundary` únicamente a los call sites pro y split aún no aislados.

### Paso 3: Pruebas y verificación
- [ ] Probar repaint cuando cambie una entrada visible y no-repaint cuando el estado sea igual.
- [ ] Probar reutilización, capacidad, eviction y disposal del cache.
- [ ] Probar que los call sites de alta frecuencia mantienen el límite de repaint.
- [ ] Ejecutar suite DJ, `flutter analyze --no-pub`, límites de LOC/SCC y CI completo.
- [ ] Comparar timeline de repaint/layout antes y después en una sesión de render determinista; sin cambios de píxeles.

## 4. Estrategia de Rollback

- **Punto de restauración Git:** `ee741382093e07cfdd7a2906eb47e38a20f501fb` (base `qa` al iniciar).
- **Mitigación:** revertir el commit de UX-07. Los cambios no alteran contratos de dominio ni audio.

## 5. Definition of Done

- [ ] Criterios de aceptación de #792 satisfechos y documentados.
- [ ] Sin `TextPainter` retenidos tras disposal/eviction y sin crecimiento por encima de 64 entradas por canvas.
- [ ] Sin cambio visual; telemetría y controles siguen reaccionando.
- [ ] Suite enfocada, análisis estático, SCC/LOC y CI en verde.
