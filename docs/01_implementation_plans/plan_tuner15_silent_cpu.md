# Plan de Implementación: TUNER-15, reposo DSP tras silencio

## Metadatos del Plan

- **ID del Plan:** `PLAN-F3-TUNER-2026-015`
- **Título de la Implementación:** Dormir el worker DSP tras silencio continuo
- **Fase del Proyecto:** Fase 3
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0322](../../04_adrs/0322_tuner15_silent_worker_sleep.md)
- **Documento Funcional Base:** [Especificación TUNER-15](../../03_technical_specifications/tuner15_silent_worker_sleep.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Tras 2 s continuos de señal inferior al umbral de silencio del estimador, dejar de transferir cuadros al Isolate DSP y resetear su historial una sola vez. Reanudar el procesamiento con el primer cuadro sobre el umbral.

### 1.2 Límites del Alcance

- **Incluido:** política de reposo basada en `AudioPcmFrame.rmsDb`, comando único de reset, reinicio de estado DSP y pruebas deterministas.
- **Excluido:** detener captura del micrófono, cambiar la frecuencia de muestreo, modificar umbral acústico de MPM o añadir temporizadores/bucles al Isolate.

## 2. Análisis de Dependencias y Tecnologías

- **SDKs/dependencias:** sin cambios; se usan las versiones fijadas.
- **Riesgo FFI:** ninguno. El mensaje de control reutiliza el puerto de Isolate existente.
- **Rendimiento:** el productor ya recibe RMS dBFS calculado durante la captura; tras 2 s se evita copiado de PCM, transferencia y procesamiento DSP de cuadros silenciosos. No se detiene la captura.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Política
- [x] Definir umbral de silencio en dBFS a partir de RMS `0.005` del estimador.
- [x] Definir transición temporal: procesar hasta 2 s, solicitar reposo una vez y descartar cuadros siguientes.

### Paso 2: Infraestructura
- [ ] Aplicar política en la suscripción de captura.
- [ ] Resetear estado del pipeline al entrar en reposo.
- [ ] Reanudar de inmediato ante cuadro activo.

### Paso 3: Presentación
- [x] Sin cambios visuales ni contratos de view model.

### Paso 4: Pruebas y limpieza
- [ ] Pruebas de límites temporales, retorno de señal, marcas temporales no monótonas y reset DSP.
- [ ] `flutter analyze --no-pub`, pruebas dirigidas, SCC, LOC y CI completos.
- [ ] `git diff --check`.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `6f24596b` (base `qa`).
- **Mitigación:** revertir la política y el mensaje de reset; la ruta de procesamiento por cuadro permanece igual que antes.

## 5. Criterios de Aceptación

- [ ] El cálculo de silencio no introduce asignaciones por cuadro ni bucles de espera.
- [ ] A los 2 s se envía exactamente un comando de reposo y se dejan de enviar cuadros quietos.
- [ ] El primer cuadro activo reanuda análisis con estado deslizante limpio.
- [ ] Las reglas de ruido MPM y la latencia al reanudar se conservan.
- [ ] Pruebas, analyzer, SCC, límite 700 LOC, CI y secret scan pasan.
