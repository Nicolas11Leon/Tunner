# ADR-0304: acotar warnings del proveedor miniaudio

- **Estado:** Accepted
- **Fecha:** 2026-12-13
- **Dominio:** Motor de audio C11 / Build

## Contexto
GCC 13.3, al compilar el motor con `-Wall -Wextra`, informa tres warnings dentro de la cabecera vendorizada miniaudio: variable asignada y no usada y dos resultados de `read` ignorados. Ninguno pertenece al código fuente de Tunner. Desactivar opciones globales o editar la dependencia ocultaría errores o produciría un fork difícil de mantener.

## Decisión
Envolver únicamente la inclusión de `miniaudio.h` con `#pragma GCC diagnostic push/pop`, ignorando dentro de ese intervalo `-Wunused-but-set-variable` y `-Wunused-result` en GCC/Clang. Mantener las opciones estrictas activas y no cambiar el proveedor.

## Consecuencias
- **Positivas:** salida de compilación limpia y warnings propios siguen visibles.
- **Negativas:** los dos diagnósticos elegidos no se reportarán en la cabecera del proveedor.
- **Riesgos:** versiones futuras del proveedor podrían volver innecesaria la supresión; se debe reevaluar al actualizar miniaudio.
