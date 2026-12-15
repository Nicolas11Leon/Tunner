# PLAN-DJ-20-2026-01 — Preescucha Cue dedicada

- **Fase:** Fase 3
- **Estado:** En progreso
- **ADR relacionado:** [ADR-0327](../04_adrs/0327_dj20_isolated_cue_preview.md)
- **Documento funcional base:** [Especificación DJ-20](../03_technical_specifications/dj20_cue_preview_player.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Permitir audicionar muestras de presets y obras del loader por la salida Cue física antes de cargarlas a Deck A/B.

### 1.2 Límites

- **Incluido:** puerto de dominio, adaptador nativo playback-only, servicio acotado de preview, controles de navegador y tests.
- **Excluido:** nueva biblioteca de archivos, preview de rutas importadas no visibles, mezcla cue/master, cambios al procesamiento o al transporte de decks.

## 2. Dependencias y tecnologías

Dart/Flutter y motor C11/miniaudio existentes. Sin dependencias nuevas. El preview crea un motor aislado y de corta vida; se configura con el ID del dispositivo Cue seleccionado. No accede a canales de captura.

## 3. Ejecución

1. Formalizar el flujo de usuario, la especificación y la decisión de aislamiento nativo.
2. Añadir el puerto Cue y la entrada de inicio playback-only a FFI/C11.
3. Implementar el servicio que valida el dispositivo, limita el buffer, reemplaza/detiene la muestra y libera recursos.
4. Inyectar el Cue seleccionado desde la raíz de composición; exponer el servicio desde ViewModel.
5. Añadir preview a las filas Club/Repertorio por botón, clic secundario, hover y long press.
6. Validar fallos, estado de decks, callback, análisis, tests y CI.

## 4. Estrategia de rollback

Restaurar el commit base de `qa`; quitar el preview y su nuevo entrypoint playback-only. Los datos de pistas y preferencias no cambian.

## 5. Criterios de aceptación

- Preview audible exclusivamente en el dispositivo físico Cue enumerado.
- Sin captura de micrófono, audio en master ni alteración de los decks.
- Duración máxima de 10 s, cancelación determinista y recursos liberados.
- Pruebas de presentación e infraestructura y CI completa verdes; PR hacia `qa` cierra #687.
