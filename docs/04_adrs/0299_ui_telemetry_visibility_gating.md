# ADR-0299: Gate de telemetría UI por visibilidad de vista

- **Estado:** Accepted
- **Fecha:** 2026-12-13

## Contexto

Los ViewModels de DJ y Media Vault necesitan timers durante playback, automix o grabación para mantener posición, loops y captura. Esos timers también publican cada cuadro a notifiers de Flutter aunque las vistas estén ocultas. Cancelarlos por visibilidad detendría o desincronizaría el audio.

## Decisión

Separar el estado interno de audio de la publicación visual. `setUiTelemetryVisible(bool)` gatea las asignaciones a notifiers, pero deja avanzar timers cuando mantienen trabajo de audio. `DjStudioWorkstationView` deriva visibilidad de `TickerMode` en el shell; `MediaVaultWorkspaceModal` comunica montaje y cierre. Al recuperar visibilidad, cada ViewModel publica una instantánea actual.

## Consecuencias

- Los widgets ocultos dejan de reconstruirse por telemetría.
- Playback, loops y grabación conservan continuidad en segundo plano.
- Un ticker de audio activo no desaparece mientras la UI esté oculta; el ahorro se limita a publicaciones y trabajo de presentación.
- Los estados inactivos no crean timers gracias al ciclo de vida existente.

## Alternativas Consideradas

- Cancelar todos los timers al ocultar: descartado porque interrumpe el transporte de audio y el mezclado de grabación.
- Mantener timers y notifiers sin cambios: descartado porque produce reconstrucciones sin una UI visible.
