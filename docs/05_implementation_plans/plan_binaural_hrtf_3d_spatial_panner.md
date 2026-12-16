# Plan de Implementación: Panner Binaural Analítico C11 para Auriculares

---

## Metadatos del Plan

- **ID del Plan:** `PLAN-DSP-03-2026-001`
- **Título de la Implementación:** Integración del panner binaural analítico en el render C11
- **Fase del Proyecto:** Fase 2
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0314](../04_adrs/0314_native_rt_binaural_panner.md)
- **Documento Funcional Base:** [DOC-DSP-03](../03_technical_specifications/dsp03_native_binaural_panner.md)
- **Caso de Uso:** [UC-111](../02_use_cases/111_uc_binaural_hrtf_3d_spatial_panner.md)
- **Issue Asociado:** [#649](https://github.com/Nicolas11Leon/Tunner/issues/649)
- **Issue Asociado:** [#38](https://github.com/Nicolas11Leon/Tunner/issues/38)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Trasladar al motor C11, mediante comandos FFI consumidos por el render, la aproximación analítica ITD/ILD que ya existe en `BinauralPannerEngine`. El nuevo procesamiento tendrá memoria fija por pista y permitirá aplicarlo a audio monofónico en modo de práctica con auriculares. No se implementan HRIR medidas ni una HRTF individualizada.

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Estado de panner por pista y procesamiento C11 sin asignaciones en el render.
  - Comando ABI estable para activar/bypassear el panner y fijar azimut con transición suavizada.
  - Wrapper en `NativeAudioEngineFfi`.
  - Pruebas de salida con impulsos a centro, ±90° y plano posterior, barrido y bypass.
  - API FFI utilizable por los consumidores de audio; activación de preset y controles UI en DSP-03B (#913).
- **Excluido (Out-of-Scope):**
  - HRIR/HRTF medidas, datos SOFA, personalización anatómica y seguimiento de cabeza.
  - Cambiar el modelo de dominio Dart o presentar el panorama como HRTF real.

---

## 2. Análisis de Dependencias y Tecnologías

- **Lenguaje:** Dart Puro (Domain Layer).
- **Estructura:** Búferes circulares de tamaño estático (64 muestras) en `Float32List`.
- **Rendimiento:** Latencia de cómputo $< 0.1\text{ ms}$ por búfer de 512 muestras.

---

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Contrato y base documental
- [x] Auditar el panner Dart existente y distinguir su aproximación analítica de una HRTF medida.
- [x] Acordar comandos por pista y mantener el cálculo físico documentado en el dominio.
- [x] Registrar la decisión C11/FFI en ADR-0314 y describir el contrato funcional en DOC-DSP-03.

### Paso 2: Render C11 y contrato FFI
- [x] Añadir estado fijo de retardo y filtros ILD por pista al motor.
- [x] Implementar ITD de Woodworth, ILD de un polo y rampas de parámetros sin trabajo de asignación/bloqueo en callback.
- [x] Añadir comando de configuración y wrapper FFI con validación de índices y rangos.

### Paso 3: API de pista
- [x] Exponer enable/bypass y azimut por pista para uso de los consumidores de audio.
- [x] Evitar procesamiento binaural mientras el panner esté deshabilitado.
- [x] Dejar la activación de preset y el control UI explícitamente a DSP-03B (#913).

### Paso 4: Pruebas y validación
- [ ] Verificar con pruebas FFI impulso/simetría, retardo a 44.1/48 kHz, ILD, bypass y barrido de azimut en la cabeza rebaseada.
- [x] Extender el guard RT para ejercicio con fuente activa; el render medido reporta `forbidden_calls=0`.
- [x] Añadir prueba FFI que confirma el efecto en el buffer de salida.
- [ ] Ejecutar CI completo, analyzer, pruebas relacionadas y revisar cobertura.

---

## 4. Criterios de Aceptación (Definition of Done)

1. ITD máximo calculado y probado con $\Delta t=(r/c)(1+\pi/2)$, sin exceder 0.7 ms para $r=0.0875$ m y $c=343$ m/s.
2. Cambios de azimut suavizados; bypass conserva la salida previa bit a bit salvo efectos ya existentes.
3. Callback sin I/O, memoria dinámica, mutex ni espera; estado de panner fijo por pista.
4. Pruebas nativas/FFI y CI verde; `flutter analyze` sin incidencias.
5. ADR-0314, DOC-DSP-03, UC-111 y este plan describen el algoritmo como aproximación analítica ITD/ILD, no como HRTF medida.
