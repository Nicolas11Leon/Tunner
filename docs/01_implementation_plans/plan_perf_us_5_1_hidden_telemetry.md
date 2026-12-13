# Plan PERF-US-5.1: Telemetría visual consciente de visibilidad

## Metadatos del Plan

- **ID del Plan:** `PLAN-PERF-2026-560`
- **Título de la Implementación:** Silenciar publicaciones UI en vistas inactivas
- **Fase del Proyecto:** Global, eficiencia energética y captura de audio
- **Estado:** Propuesto
- **ADR Relacionado:** [ADR-0299](../04_adrs/0299_ui_telemetry_visibility_gating.md)
- **Documento Funcional Base:** [Especificación PERF-US-5.1](../03_technical_specifications/perf_us_5_1_hidden_tab_telemetry.md)

## 1. Alcance y Objetivos

### 1.1 Objetivo Primario

Evitar emisiones de telemetría a widgets que no están visibles sin detener reproducción, automix ni grabación, y entregar una instantánea actual cuando la vista vuelve.

### 1.2 Límites del Alcance

- **Incluido:** `DjConsoleViewModel` y su notifier de telemetría; extracción de reloj/notifier de playback a `MediaVaultPlaybackController`; vínculo DJ con `TickerMode` en `MainShellBody`; vínculo Media Vault con apertura y cierre del modal; extracción del panel de timeline del modal para respetar 700 LOC; pruebas de visibilidad y continuidad de playback.
- **Excluido:** cancelar relojes requeridos para mantener playback, reiniciar el audio al ocultar una vista, reducir la frecuencia del DSP o apagar servicios de audio en segundo plano.

## 2. Dependencias y Tecnologías

- Sin dependencias nuevas; se usan `TickerMode`, `ValueNotifier`, `Timer` y `Stopwatch` existentes.
- No se cambia el contrato de los motores de audio ni el formato de sesiones.
- El ticker DJ solo existe mientras hay trabajo activo; el ticker Media Vault solo existe durante playback.

## 3. Plan Paso a Paso

### Paso 1: Contrato de visibilidad
- [ ] Añadir `setUiTelemetryVisible(bool)` al ViewModel DJ y publicar una instantánea al volver a visible.
- [ ] Conectar el estado heredado de `TickerMode` del `MainShellBody` con el ViewModel.

### Paso 2: Media Vault
- [ ] Extraer reloj, estado de playback y notifier a `MediaVaultPlaybackController` para mantener ambos archivos bajo 700 LOC.
- [ ] Separar la posición interna de playback de la publicación a `playheadMsNotifier`.
- [ ] Silenciar publicaciones mientras el modal está cerrado y sincronizar la posición actual al abrirlo.
- [ ] Conectar apertura/cierre del modal al estado de visibilidad.
- [ ] Extraer el panel de timeline si el check de LOC detecta que el modal modificado excede 700 líneas.

### Paso 3: Verificación
- [ ] Probar ausencia de emisiones ocultas y reanudación inmediata de la UI.
- [ ] Probar que deck, automix, grabación, loop y audio Media Vault continúan sin cambios.
- [ ] Ejecutar análisis, pruebas focalizadas, LOC/SCC y CI completo.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `ee741382093e07cfdd7a2906eb47e38a20f501fb` (`origin/qa`).
- **Mitigación:** revertir el commit PERF-US-5.1; se restaura la publicación continua de notifiers y no requiere migración de datos.

## 5. Definition of Done

- [ ] Ningún notifier visual emite mientras su UI está oculta.
- [ ] Al mostrar la UI, los valores reflejan el estado más reciente.
- [ ] No se detiene ni altera playback o grabación en segundo plano.
- [ ] Pruebas, análisis estático, LOC/SCC y CI quedan verdes.
