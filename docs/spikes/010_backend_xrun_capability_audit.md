# Auditoría de capacidad de señalización XRUN por backend

## Metadatos

- **ID:** SPIKE-DSP-09-2026-010
- **Estado:** Concluido
- **Fecha:** 2026-12-13
- **Alcance:** distinguir pérdida en anillos de aplicación, discontinuidad de captura y XRUN real del dispositivo.

## Hallazgo

La API pública común de miniaudio no expone un contador portable de XRUN de dispositivo. El contador `capture_overruns` del motor cuenta frames que no cupieron en el ring SPSC de captura de Tunner; no mide fallos del dispositivo. Las rutas internas de recuperación de miniaudio tampoco son un contrato observable para la aplicación. No se deben inferir XRUN por duración del callback, silencio, pérdida en ring ni logs internos.

## Matriz de capacidad

| Backend | Señal | Límite | Decisión |
|---|---|---|---|
| API común miniaudio | Sin contador común documentado | No distingue XRUN de demora/pérdida interna | No publicar contador universal |
| Android AAudio | `AAudioStream_getXRunCount` (API 26+) | Algunos streams/dispositivos pueden no reportarlo | Adaptador opcional con capability explícita |
| Windows WASAPI | `AUDCLNT_BUFFERFLAGS_DATA_DISCONTINUITY` en captura | Discontinuidad de captura, no underrun genérico de salida | Nombre específico de discontinuidad |
| Apple Audio Unit | `kAudioUnitProperty_LastRenderError` | Error de render no equivale necesariamente a starvation | Exponer como error de render |
| ALSA | ALSA detecta/recupera XRUN internamente | miniaudio no expone contador estable en API común | Integración específica solo con soporte mantenido |

## Recomendación

1. Mantener semántica de `capture_overruns` como frames descartados por ring lleno.
2. Si se implementa telemetría, separar `device_xruns`, `capture_discontinuities`, `render_errors` y capacidad (`supported`, `unsupported`, `unknown`).
3. Incrementar solo desde señal oficial; callback limitado a operaciones atómicas/preasignadas.
4. Ausencia de señal significa desconocido, no cero.
5. Posponer contador universal hasta tener cobertura verificable por backend.

## Evidencia y referencias

- Código: `native/engine/tunner_audio_engine_mix.c` suma `frames - to_write` al llenar el ring; `native/engine/tunner_audio_engine_devices.c` publica ese contador.
- [Discusión de miniaudio #1143](https://github.com/mackron/miniaudio/discussions/1143).
- [Android `AAudioStream_getXRunCount`](https://developer.android.com/ndk/reference/group/audio?authuser=00).
- [WASAPI `DATA_DISCONTINUITY`](https://learn.microsoft.com/en-us/windows/win32/api/audioclient/ne-audioclient-_audclnt_bufferflags).
- [Apple `LastRenderError`](https://developer.apple.com/documentation/audiotoolbox/kaudiounitproperty_lastrendererror?language=_2).

## Criterios de salida
- [x] Diferenciada pérdida del ring de XRUN del dispositivo.
- [x] Capacidades y límites por plataforma documentados.
- [x] Regla para métricas parciales sin falsos positivos.
- [x] Recomendación de alcance implementable.

