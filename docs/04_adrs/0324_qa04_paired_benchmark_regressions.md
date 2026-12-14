# ADR-0324: Comparación pareada del benchmark DSP-05 en CI

- **Estado:** Aceptado
- **Fecha:** 2026-12-14

## Contexto

Las mediciones absolutas dependen del host. Un baseline persistido desde otra máquina o una ejecución histórica puede confundir deriva del runner con cambios del código.

## Decisión

En cada PR, ejecutar cinco rondas alternadas del mismo benchmark AOT de `base.sha` y `head.sha` en cada runner Linux/macOS, cambiando el orden inicial. Exportar JSON por ronda y comparar la mediana de los p95 dentro del mismo host. Una métrica temporal falla solo cuando aumenta más de 20% y más de 10 µs. JSON inválido, ventanas descartadas o rondas incompletas fallan siempre. RSS se reporta, no se usa como gate.

## Consecuencias

- La comparación reduce diferencias por máquina y corridas atípicas; publica JSON crudo por ronda para auditoría en el propio PR.
- El umbral filtra variaciones pequeñas; regresiones inferiores pueden no bloquear y requieren inspección del reporte.
- Sigue siendo un benchmark sintético AOT y no representa latencia end-to-end del dispositivo ni GPU/UI.
- Las cinco rondas añaden tiempo de CI; la compilación de base y head sigue duplicada por plataforma.
