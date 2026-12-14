# ADR-0321: Recuperar directorios huérfanos de transcodificación al iniciar

- **Estado:** Aceptado
- **Fecha:** 2026-12-14

## Contexto

La transcodificación guarda entradas y salida intermedia en directorios `tunner_transcode_*` de `Directory.systemTemp`. Un bloque `finally` limpia las ejecuciones que terminan normalmente, pero un cierre forzado del proceso puede impedir su ejecución. El cierre de la app tampoco garantiza un callback de limpieza ante terminación del SO.

## Decisión

Al iniciar, enumerar solo la raíz temporal del sistema y eliminar directorios cuyo nombre empiece por `tunner_transcode_` y cuya última modificación tenga más de 24 horas. Ejecutar la operación de forma asíncrona, sin bloquear `runApp`; fallos individuales se registran y no abortan el inicio. Mantener el `finally` por operación.

El umbral supera en 2,880 veces el timeout de 30 segundos de ffmpeg. El filtro por prefijo y por tipo de directorio restringe la propiedad; el barrido no sigue enlaces ni inspecciona subdirectorios ajenos.

## Consecuencias

- Los residuos de una caída se recuperan en el siguiente inicio.
- Las transcodificaciones normales siguen limpiando inmediatamente.
- Los residuos más recientes que 24 horas se conservan hasta el siguiente barrido posterior al umbral.
- No se puede garantizar limpieza inmediata cuando el SO termina el proceso; la recuperación es deliberadamente eventual.
- No se añaden dependencias ni cambios a dominio, FFI o callback de audio.
