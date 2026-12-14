# ADR-0303: Remuestreo polifásico en reproducción de clips C11

- **Status:** Proposed
- **Context:** El callback de clips del motor C11 usa interpolación lineal. El sinc actual vive en DSP por lotes, calcula seno/coseno durante el procesamiento y su helper mono reserva un objeto; no es seguro ni eficiente para el callback de audio.
- **Decision:** Añadir un remuestreador privado polifásico de 28 taps con 24 bandas de cutoff y 256 fases, tabla precomputada durante la creación del motor y liberada durante su destrucción. Usar SSE2 y NEON cuando estén disponibles y kernel escalar como fallback. No cambiar el ABI público ni el flujo de presentación.
- **Consequences:** Una tabla de 672 KiB por motor mejora la respuesta y aplica antialias al decimar. El costo fijo de inicialización y memoria es explícito. Pruebas espectrales deben proteger la tolerancia al cuantizar cutoff y fase; la prueba RT protege de asignaciones y locks en callback. Si un backend SIMD no compila, el fallback escalar mantiene soporte.
