# ADR-0324: Comparación pareada del benchmark DSP-05 en CI

- **Estado:** Aceptado
- **Fecha:** 2026-12-14

## Contexto

Las mediciones absolutas dependen del host. Un baseline persistido desde otra máquina o una ejecución histórica puede confundir deriva del runner con cambios del código.

## Decisión

En cada PR, ejecutar cinco rondas alternadas del mismo benchmark AOT de `base.sha` y `head.sha` en cada runner Linux/macOS, cambiando el orden inicial. Exportar JSON por ronda y comparar la mediana de p50 de FFT Dart, procesamiento C y CPU por ventana. Una métrica típica falla solo cuando aumenta más de 20% y más de 10 µs. p95 y submit→snapshot se informan como diagnóstico, sin gate, por el jitter observado incluso al medir código idéntico. JSON inválido, ventanas descartadas o rondas incompletas fallan siempre. RSS se reporta, no se usa como gate.

## Consecuencias

- La comparación reduce diferencias por máquina y corridas atípicas; publica JSON crudo por ronda para auditoría en el propio PR.
- El umbral filtra variaciones pequeñas; una degradación exclusiva de la cola p95 requiere inspección del reporte y no bloquea automáticamente.
- Sigue siendo un benchmark sintético AOT y no representa latencia end-to-end del dispositivo ni GPU/UI.
- Las cinco rondas añaden tiempo de CI; la compilación de base y head sigue duplicada por plataforma.
