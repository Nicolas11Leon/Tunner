# ADR 0218: Pipeline de captura sin copias redundantes y frecuencia de muestreo efectiva (A2-US-1.9)

- **Estado:** Aprobado
- **Fecha:** 2026-11-30
- **Autor:** Equipo Tunner
- **Documento Base:** [DOC-AUDIO-2026-109](../03_technical_specifications/capture_pipeline_zero_copy_and_effective_sample_rate_specification.md) y [PLAN-P1-AUDIO-2026-109](../05_implementation_plans/plan_a2_us_1_9_zero_copy_capture_pipeline_and_effective_sample_rate.md)
- **Refina:** A2-US-1.8 (handshake del worker y reinicio por caida)

---

## 1. Contexto

El PR #402 (A2-US-1.9, issue #318) se integro sin cambios de codigo: describia `TransferableTypedData`, buffers scratch preasignados y frecuencia de muestreo efectiva, pero `lib/` no contenia ninguno. El estado real era:

- `StudioAudioInputEngine` etiquetaba los cuadros con la frecuencia **solicitada**. El plugin `record` no expone la entregada, e iOS/macOS recortan a 48000 Hz. Asumir 44100 Hz sobre una captura real de 48000 Hz desplaza el tono $1200\cdot\log_2(44100/48000) = -146.7$ cents.
- Cada bloque PCM se copiaba al menos seis veces entre el plugin y el estimador (cuadro `Float32List`, anillo sin lectores, copia estructurada del `SendPort`, fusion de byte impar, conversion a `Float64`, acondicionamiento) y la ventana de telemetria tres veces con boxing de `double`.
- `McleodPitchMethod.estimatePitch` reservaba arreglos $O(N)$ por llamada (~43 veces por segundo).
- Las constantes del worker (4096, 2048, 1024, 0.65, byte pendiente) carecian de derivacion matematica (AGENTS.md 5.3).

## 2. Decision

1. **Frecuencia efectiva en el contrato de dominio.** `IStudioAudioInputEngine.effectiveSampleRate` (Dart puro). La implementacion de infraestructura la obtiene por **negociacion** (solicitada acotada por el limite del plugin por plataforma, que ademas se pasa a `RecordConfig`) y por **medicion** del caudal con `SampleRateEstimator` (Dart puro, constantes derivadas en la especificacion). Se descarto confiar en la solicitada (falso en iOS/macOS), consultar al plugin (no hay API) y parsear cabeceras (el stream es PCM crudo).
2. **Propagacion unica por cuadro.** `AudioPcmFrame.sampleRate` lleva la efectiva; `PitchDetectorService` reenvia un `int` al worker en el handshake, tras `startCapture` y en cada cambio. El reinicio por caida envia la vigente.
3. **Ruta de datos con una copia obligatoria.** `TransferableTypedData.fromList` hacia el worker (una copia por bloque), `AudioPcmFrame.samples` perezoso con RMS/pico en una pasada, eliminacion del `AudioRingBuffer` sin lectores del motor de captura, y `TransferableTypedData` tambien para la ventana de telemetria (el consumidor recibe un `Float64List` propio). Se descarto memoria compartida mediante FFI por su complejidad de propiedad frente a una ganancia de una copia de ~2 KiB por bloque.
4. **Scratch preasignado.** `Pcm16ChunkDecoder` (un byte pendiente en lugar de fusionar buffers), `SignalConditioningFilter.conditionInto` in situ y `McleodScratch` para NSDF, prefijos de energia y tablas de picos. Un `TransferableTypedData` es de un solo uso y nunca se reutiliza; los scratch nunca cruzan Isolates sin copiarse.
5. **Logica DSP del worker extraida a dominio.** `PitchAnalysisPipeline` (sincrono, sin `dart:isolate`) permite probar exactitud en cents por frecuencia sin Isolate; el entry point queda como carcasa fina.
6. **Ventana dependiente de $f_s$.** $N$ = menor potencia de dos $\ge \lceil 2.25 \cdot f_s/27.5 \rceil$, hop $N/4$, primera estimacion $N/2$. Coincide con los valores previos a 44100 y 48000 Hz (4096, 1024, 2048) y corrige el registro grave a 96000 Hz (8192) y la sobredimension a 16000 Hz (2048).
7. **Frecuencia efectiva tambien en el DC-blocker** (antes fijo a 44100 Hz).

## 3. Consecuencias

### 3.1 Positivas
- Exactitud menor a 1 cent independiente de la frecuencia entregada por la plataforma (verificado a 16000, 44100 y 48000 Hz; $A_0$ a 96000 Hz).
- Cero asignaciones $O(N)$ en el worker en regimen estacionario; memoria constante (~208 KiB a 44100 Hz).
- Constantes DSP trazables a formulas (`TunerDspConstants`).

### 3.2 Compromisos y Mitigaciones
- La correccion por medicion tarda como minimo ~4.5 s (calentamiento de 0.5 s y dos ventanas disjuntas de 2 s). Hasta entonces se usa la frecuencia negociada: si la plataforma entrega 48000 Hz y se negocio 44100 Hz (o a la inversa) hay hasta $\pm 146.7$ cents de error en ese lapso. Aceptado: el fallo seguro es no corregir.
- Se anade un miembro abstracto a `IStudioAudioInputEngine`: los dobles de prueba que lo implementan deben declarar `effectiveSampleRate` (dos actualizados).
- Los workers de prueba que inspeccionaban `Uint8List` deben aceptar `TransferableTypedData` (actualizado `a2_us_1_8_...`).
- La latencia de analisis ($N/f_s$ = 85 a 128 ms) es intrinseca a resolver $A_0$ y no cumple el objetivo sub-10 ms de AGENTS.md 4.1, que aplica a captura y reloj; una ventana adaptativa por registro queda como trabajo futuro.

## 4. Verificacion

- `grep -rn "TransferableTypedData\|effectiveSampleRate" lib/` devuelve las implementaciones.
- `test/core/audio/a2_us_1_9_effective_sample_rate_capture_test.dart` y `test/features/tuner/a2_us_1_9_zero_copy_capture_pipeline_test.dart` en verde; `flutter analyze --no-fatal-infos` limpio.

## 5. Addendum B-1 / I-4 (2026-11-30)

- **Ventanas disjuntas.** La primera version medio cada punto de control desde $t_0$ acumulado: una misma anomalia contaba dos veces y, con un bloque tardio, dos puntos de control se disparaban con la misma medida, fijando una frecuencia erronea de forma permanente (pre-buffer de 250 ms a 44100 Hz corregido a 48000 Hz; atasco unico con perdida corregido a 44100 Hz sobre 48000 Hz real). Ahora cada punto de control mide solo desde el anterior, se descartan 500 ms iniciales, y un bloque con elapsed $\ge 2T$ evalua una sola ventana y reancla.
- **Reinicio y cambio de dispositivo.** `startCapture` (tambien tras `setInputDevice`) crea un estimador nuevo: un dispositivo distinto puede entregar otra frecuencia, por lo que no se hereda la medida anterior. Durante ~4.5 s se usa la negociada (hasta 146 cents de error si difiere de la real).
- **AudioRingBuffer eliminado.** Solo lo instanciaba `MemoryStudioAudioInputEngine`, que ademas materializaba un `Float32List` por cuadro. Se retira la clase y su test (las aserciones de `AudioPcmFrame` y del motor se conservan).
- **96000 Hz.** El spike [005](../spikes/005_pitch_pipeline_cost_per_hop_by_sample_rate.md) mide 137 % de carga por hop a 96000 Hz; se propone diezmado a $f_{ref}$ = 48000 Hz como trabajo futuro con ADR propio.
