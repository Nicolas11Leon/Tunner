# ADR-0311: Instrumentar el callback real para DSP-18

- **Estado:** Aceptado
- **Fecha:** 2026-12-13

## Contexto

El verificador existente envolvía símbolos de asignación y mutex, pero llamaba directamente al render core con una pista sine. No ejercitaba el adaptador miniaudio ni el callback pull SF2, por lo que la evidencia no cubría todas las rutas principales declaradas en DSP-18.

## Decisión

Ampliar el probe nativo para invocar `_tunner_ma_duplex_callback` con un `ma_device` sintético y buffers preasignados. Medir el motor con tono, entrada de captura, callback pull, clip PCM y sintetizador SF2 ya inicializado. Mantener toda inicialización y destrucción fuera de la ventana medida.

## Consecuencias

- El test valida el mismo adaptador que conecta miniaudio con el render de producción, sin requerir hardware de audio en CI.
- La ruta SF2 queda cubierta con el SoundFont existente y la cola lock-free de eventos.
- El probe no garantiza la seguridad de callbacks de terceros que el motor permite inyectar.
- GNU ld `--wrap` limita esta estrategia a la suite nativa Linux de CI; otras plataformas requieren sus propias herramientas de instrumentación.
