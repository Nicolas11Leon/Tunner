# Tunner Suite Release Notes

**Fecha de Generación:** 2026-12-01  
**Versión:** 1.0.1 (Actualización Veraz Automatizada - A2-US-2.6)  
**Licencia:** GNU AGPLv3  
**Métricas del Sistema:**
- **Casos de Uso Formales (`docs/02_use_cases/`):** 220
- **ADRs Aprobados (`docs/04_adrs/`):** 221
- **Pruebas Automatizadas (`test/`):** 1449 pruebas en 339 archivos
- **Código Fuente (`lib/`):** 518 archivos Dart (165634 líneas de código LOC)
- **Latencia Real de Captura y DSP:** ~23.2 ms de búfer de captura (1024 / 44100 Hz) + 0.11 ms a 0.50 ms de cómputo en Isolate por hop (C99 FFT FFI / Dart FFT), validado en Spike 002.
- **Plataformas Soportadas (Decisión D-6):** Linux, Android, Windows, macOS (Soporte nativo local; Web retirada del scope).
