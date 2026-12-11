# DOC-DSP-18 · Verificación de la ruta crítica C11

Global · En revisión · 2026-12-10 · Codex

## Fundamento y contrato

El callback dúplex de miniaudio delega en tunner_engine_render_block. El control GNU ld reemplaza las referencias de los objetos enlazados a malloc, calloc, realloc, free y pthread_mutex_lock. Se cuentan llamadas únicamente mientras se ejecutan las entradas de render. El motor se crea, configura y destruye fuera de la región medida.

## Arquitectura y alcance

La sonda usa el mismo código fuente del motor que la compilación de producción. Comprueba la alineación natural del puntero a TunnerEngineMeters según el ABI C de la plataforma y verifica que el motor procesó ambas entregas. La comprobación cubre las rutas ejecutadas y las referencias enlazadas en Linux. Las llamadas internas de otras bibliotecas dinámicas y el controlador físico requieren instrumentación adicional.

## Validación

Ejecutar bash native/engine/tests/check_realtime.sh desde cualquier directorio. El código de salida distinto de cero bloquea CI.
