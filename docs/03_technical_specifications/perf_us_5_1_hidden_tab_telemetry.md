# Especificación PERF-US-5.1: Telemetría visual consciente de visibilidad

## Metadatos

- **ID del Documento:** `DOC-PERF-2026-560`
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Mantenedor Tunner

## 1. Resumen Ejecutivo

Los timers DJ y Media Vault solo trabajan cuando existe reproducción, grabación o automix activo. En ese estado también mantienen progreso, loops y captura de audio, por lo que detenerlos al ocultar una pestaña interrumpiría funciones audibles. Aun así, los ViewModels emiten cada cuadro a notifiers conectados a vistas ocultas.

Esta especificación separa el trabajo necesario para el transporte de audio de las publicaciones visuales. La vista activa recibe notificaciones periódicas; una vista oculta conserva el estado interno y el audio, pero no notifica a widgets. Al volver, publica una instantánea actual.

## 2. Contexto y Fundamento

### 2.1 Estado Actual

- `DjVmContext.syncTickerLifecycle` ya cancela el ticker si no hay decks reproduciendo, grabación ni automix. Si hay trabajo activo, `DjVmTickerTelemetryController` avanza estado y publica `telemetryNotifier` a 30 Hz aunque el tab DJ esté oculto.
- `MediaVaultViewModel` crea el ticker únicamente durante playback. Este actualiza el playhead y reinicia el audio al envolver el timeline. Detenerlo al cerrar el modal podría detener o desincronizar el loop.
- `TickerMode` ya recibe la selección de pestaña desde `MainShellBody`.

### 2.2 Fundamento

La visibilidad controla la necesidad de renderizado, no la continuidad de la fuente de audio. Por eso el ticker interno sigue corriendo cuando mantiene playback o captura, mientras que la asignación a `ValueNotifier` queda suprimida. Al restablecer visibilidad se emite el último estado interno una sola vez.

## 3. Especificación Funcional

### 3.1 Requerimientos

- **REQ-01:** DJ ofrece `setUiTelemetryVisible(bool)`; oculto no actualiza `telemetryNotifier`, visible publica inmediatamente una instantánea actual.
- **REQ-02:** el estado visible DJ deriva del `TickerMode` asociado al tab 5 de `MainShellBody`.
- **REQ-03:** Media Vault mantiene `playheadMs` como estado interno independiente de `playheadMsNotifier`.
- **REQ-04:** con el modal Media Vault oculto, el motor y playhead interno siguen avanzando, incluidos los reinicios al final del timeline; el notifier no emite.
- **REQ-05:** al abrir el modal se publica la posición interna actual; al cerrarlo se silencian publicaciones.
- **REQ-06:** `isPlaying`, deck state, automix, grabación, loop y comportamiento audible conservan su semántica actual.
- **REQ-07:** los ViewModels no crean tickers periódicos cuando no hay playback/recording/automix activo.

### 3.2 Bordes y Errores

- Cambios repetidos al mismo estado de visibilidad no generan publicaciones redundantes.
- Cerrar una vista durante reproducción silencia UI pero no detiene el motor.
- Destruir el ViewModel cancela los timers existentes según su ciclo de vida actual.
- Cambiar visibilidad mientras el loop está activo conserva el avance y el reinicio de audio.

## 4. Diseño Técnico y Arquitectura

### 4.1 Dominio

Sin modificaciones: las entidades de deck y timeline mantienen las posiciones de reproducción y reglas de loop.

### 4.2 Datos e Infraestructura

Sin cambios en audio engine, almacenamiento ni servicios. Los timers siguen siendo de presentación y solo activos cuando hay trabajo de playback o grabación.

### 4.3 Presentación

`DjStudioWorkstationView` observa el `TickerMode` heredado y actualiza el ViewModel. `MediaVaultWorkspaceModal` marca visible su ViewModel durante su montaje y lo oculta al disponerlo. `MediaVaultPlaybackController` mantiene el reloj, estado y notifier de playback fuera de `MediaVaultViewModel`; modifica la posición interna en cada tick y sincroniza `ValueNotifier` únicamente si está visible. El panel de timeline queda en un widget de presentación propio para que todos los archivos fuente modificados cumplan el límite de 700 LOC del proyecto.

## 5. Criterios de Rendimiento y Benchmarking

- Objetivo: cero actualizaciones de notifiers visuales durante el periodo oculto.
- No añadir timers ni polling nuevos.
- Sin actividad: DJ cancela el ticker por la guarda existente; Media Vault no crea ticker.
- Playback activo pero oculto: solo el trabajo interno necesario para mantener audio/loop continúa.

## 6. Plan de Pruebas

- Contar emisiones de `telemetryNotifier` y `playheadMsNotifier` antes, durante y después de ocultar una vista.
- Verificar la instantánea/posición al recuperar visibilidad.
- Verificar avance de playback y loop en el estado oculto.
- Verificar que los ViewModels sin playback no mantienen timers.
- Ejecutar las suites de DJ, Media Vault, MainAppShell, `flutter analyze --no-pub` y CI.

## 7. Referencias Técnicas

1. `TickerMode` y `MainShellBody` para la visibilidad del tab DJ.
2. `DjVmContext.syncTickerLifecycle` y `MediaVaultViewModel.togglePlayback`.
