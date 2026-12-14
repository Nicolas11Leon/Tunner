# ADR-0322: Dejar ocioso el Isolate DSP cuando no se envía señal

- **Estado:** Aceptado
- **Fecha:** 2026-12-14

## Contexto

La ruta de captura es event-driven y no usa un bucle de sondeo, pero cada bloque de PCM silencioso se copia/transfiere y recorre acondicionamiento, filtro y compuerta RMS. El Isolate sí permite quedar inactivo naturalmente si deja de recibir mensajes.

## Decisión

Medir silencio con el RMS dBFS que ya entrega `AudioPcmFrame`. Tras 2 s por debajo del umbral MPM (RMS 0.005, equivalente a −46.0206 dBFS), enviar una señal única de reposo y no transferir más cuadros quietos. La señal provoca que el worker resetee sus filtros y ventana deslizante. El primer cuadro activo vuelve a enviarse de inmediato.

No se bloquea el Isolate con `sleep` ni se añade un timer periódico. El ahorro proviene de eliminar los mensajes y trabajo DSP mientras no hay señal útil.

## Consecuencias

- En reposo se conserva captura/rms ligero, pero se elimina transferencia PCM y análisis DSP por bloque.
- Las dos rutas mantienen los buffers preasignados; no se recrean por ciclo de sueño.
- El análisis tras reanudación requiere rellenar la ventana desde el audio nuevo, lo que evita falsos tonos basados en historial anterior.
- El contrato público de `IPitchDetectorService` y el comportamiento con señal activa no cambian.
