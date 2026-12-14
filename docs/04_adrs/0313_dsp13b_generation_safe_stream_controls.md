# ADR-0313: Aislamiento por generación para controles de streaming DSP-13B

## Estado

Propuesto para DSP-13B; implementación en curso.

## Contexto

DSP-13A ejecuta `ma_decoder` en un worker y publica PCM en un ring SPSC. Seek, loop y cancelación durante lectura requieren serializar acceso al decoder. Además, el callback no debe consumir PCM que fue leído antes de un seek.

## Decisión

Mantener un único worker propietario del decoder. El hilo de control publica solicitudes atómicas de seek/loop; el worker es quien ejecuta seek y loop. Cada seek cambia una generación. El callback solo consume una publicación cuya generación coincide con la solicitada, y descarta el ring antiguo sin esperar. El worker limpia el ring al aplicar la generación nueva antes de publicar bloques nuevos. El callback no llama a decoder ni adquiere locks.

## Consecuencias

- La propiedad única del decoder evita carreras entre seek, lectura y dispose.
- El callback puede producir silencio durante el cambio de posición; conserva su límite de tiempo real.
- Se requiere probar la barrera de generación con render concurrente para descartar publicación obsoleta en todos los interleavings.
- FLAC usa el decoder ya vendorizado y no añade dependencias.
