# Plan DSP-01: Remuestreo polifásico SIMD en reproducción de clips

## Metadatos del Plan

- **ID del Plan:** `PLAN-DSP-ENGINE-2026-647`
- **Título de la Implementación:** Remuestreador polifásico bandlimitado para clips del motor C11
- **Fase del Proyecto:** Global, motor de audio existente
- **Estado:** Completado
- **ADR Relacionado:** [ADR-0303](../04_adrs/0303_dsp01_polyphase_clip_resampler.md)
- **Documento Funcional Base:** [Especificación DSP-01](../03_technical_specifications/dsp01_polyphase_resampler.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Reemplazar la interpolación lineal de clips PCM del callback nativo por convolución windowed-sinc polifásica con tabla precomputada y acumulación SIMD portable. La salida debe conservar el tono y atenuar componentes que exceden Nyquist al reducir la frecuencia efectiva.

### 1.2 Límites del Alcance

- **Incluido:** lector de taps mono por canal con borde y loop seguros; tabla de fases/cutoffs creada fuera del callback; kernels SSE2 y NEON con fallback escalar; pruebas acústicas nativas; prueba de tiempo real y benchmark.
- **Excluido:** WSOLA/key-lock, sinc offline existente, cambios de API FFI, decodificadores, formatos de archivo y UX.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** C11 y CMake existentes; sin nuevas dependencias.
- **Riesgo Tecnológico:** agrega una tabla determinista al estado del motor, creada al inicializarlo y liberada al destruirlo. No agrega asignaciones, locks ni funciones trigonométricas al callback. SSE2 y NEON se seleccionan en compilación; el fallback escalar conserva portabilidad.
- **Costo acotado:** 24 factores de cutoff × 256 fases × 28 taps × `sizeof(float)` = 688,128 bytes por instancia del motor.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Capa de Dominio
- [x] Especificar la relación entre paso de lectura y factor de cutoff, Nyquist, tolerancias de banda pasante y rechazo de alias.

### Paso 2: Capa de Infraestructura / Datos
- [x] Medir el kernel actual y registrar el caso de referencia en el spike.
- [x] Crear la tabla polifásica fuera del callback y liberarla con el motor.
- [x] Sustituir interpolación lineal en el mezclador de clips sin modificar transporte ni API pública.
- [x] Implementar SSE2, NEON y fallback escalar con resultados numéricos equivalentes.

### Paso 3: Capa de Presentación
- [x] Sin cambios: el contrato de salida PCM y la presentación no cambian.

### Paso 4: Pruebas, Verificación y Limpieza
- [x] Verificar respuesta en banda pasante y rechazo de alias a 44.1, 48 y 96 kHz.
- [x] Verificar límites de buffer, loop, clip de un frame, mono, stereo y pasos efectivos 0.25–16.0.
- [x] Ejecutar suites nativas, análisis, pruebas enfocadas y CI; investigar y corregir cada fallo.
- [x] Confirmar cero asignaciones y bloqueos en callback; comparar tiempo de CPU contra el baseline.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `ee741382093e07cfdd7a2906eb47e38a20f501fb` (`origin/qa` al iniciar el trabajo).
- **Mitigación Inmediata:** revertir el commit de DSP-01; no se cambia el ABI y la interpolación previa puede restaurarse localmente como fallback si una plataforma no compila sus intrínsecos.

## 5. Criterios de Aceptación

- [x] Respuesta senoidal a 10 kHz dentro de ±0.2 dB en conversión 96→44.1 kHz.
- [x] Tono de 30 kHz en 96→44.1 kHz atenuado al menos 60 dB respecto al nivel de entrada.
- [x] Tono de 30 kHz a rate 4 en 96→44.1 kHz atenuado al menos 60 dB.
- [x] Diferencia SIMD/fallback escalar ≤ `2e-5` de pico en las mismas señales.
- [x] Sin asignaciones, locks o trigonometría en el callback; tablas con memoria y vida acotadas.
- [x] Pruebas nativas, análisis y CI en verde; documentación e índices actualizados.

### Evidencia CI

- GitHub Actions run [#1087](https://github.com/Nicolas11Leon/Tunner/actions/runs/49133388510), commit `cdf737b2cb35e255711763b8ff0284b40bef2afb`: build Native DSP, Android, Linux, MCP AOT, integración Linux, 4 shards de pruebas y Flutter Analyze/Test/Coverage completados en verde.
- El primer run (#1086) detectó que `hook/build.dart` no compilaba `tunner_audio_engine_resampler.c` para Native Assets. La fuente se añadió al hook en `cdf737b2`; el shard 0 y el resto de la suite pasan en el run #1087.
