# ADR-0309: Productor nativo de archivo sobre ring SPSC acotado

## Estado

Aceptado para DSP-13A; implementación en PR #905, pendiente de integración.

## Contexto

Las rutas de carga existentes decodifican archivos completos a PCM. El motor tiene un ring SPSC estéreo por pista, pero el callback no puede realizar I/O ni decodificación, y el API de escritura actual combina producción PCM con mutación del estado de pista. El cambio debe mantener memoria constante respecto a la duración y cubrir las plataformas soportadas.

## Decisión

Mantener la lectura de archivo y `ma_decoder` en un único productor nativo por pista fuera del callback. El productor publica bloques de tamaño fijo al ring SPSC existente; cuando no hay espacio, duerme 1 ms y vuelve a comprobar la bandera de stop y el espacio disponible. El callback consume lo disponible, no bloquea y conserva el silencio en underflow. Las transiciones de fuente se encolan para aplicar en render. El propietario coordina stop, join y liberación del decoder antes de destruir recursos.

No se introduce I/O de archivo en el callback, microservicio, dependencia nueva ni almacenamiento PCM proporcional al tamaño del archivo.

## Consecuencias

- La memoria PCM de reproducción queda acotada por los rings y staging buffers fijos.
- El ciclo de vida del productor debe estar sincronizado con la pista y probado bajo stop/EOF/error concurrentes; la respuesta a stop bajo backpressure está acotada por la espera de 1 ms más el join del sistema operativo.
- Las primitivas de hilo/espera deben compilar y comportarse en Windows, Apple, Linux y Android.
- Seek, loop, integración DJ y Media Vault se implementan en historias posteriores para mantener esta unidad verificable.
