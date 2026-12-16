# DOC-PERF-2026-005

- **Título Oficial:** Gating de streams broadcast de alta frecuencia
- **Estado:** Review
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Tunner

## 1. Resumen Ejecutivo

Los productores de PCM, amplitud, transporte y señales modulares pueden seguir calculando o escalando valores aunque no exista ningún suscriptor que los consuma. La especificación limita el trabajo evitable antes de publicar eventos, sin detener captura, audio, timers de transporte ni estado interno.

El inventario actual encuentra 23 controladores broadcast en `lib/`; no todos son frecuentes ni deben cambiarse. El timer de drenaje del tap maestro se mantiene durante grabación porque transfiere audio del ring buffer nativo al archivo WAV.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

Las emisiones a broadcasts sin listeners son descartadas por el contrato de `StreamController.broadcast`, pero el productor puede haber construido cuadros PCM, consultado servicios o escalado el mismo payload para múltiples destinos antes de descartarlo.

### 2.2 Fundamento Teórico / Físico / Musical

No se modifica el procesamiento acústico. Para cada destino `d`, el despacho se realiza solo cuando `controller[d].hasListener` es verdadero. La propiedad es una condición de consumo, no una señal para apagar el reloj fuente.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** El motor de entrada consulta listeners PCM/RMS/pico y no crea `AudioPcmFrame` si todas las salidas están vacías.
- **REQ-02:** Cuando se necesita más de una salida del mismo cuadro, crea un solo `AudioPcmFrame` y publica únicamente en salidas escuchadas.
- **REQ-03:** Los eventos de amplitud, duración y beat se omiten sin listeners, sin alterar grabación, transporte o avance del beat.
- **REQ-04:** `SignalBus.emit` no escala ni copia payloads para controladores destino ausentes o sin listeners.
- **REQ-05:** Enrutamiento directo y broadcast sigue entregando el evento exactamente una vez a cada destino escuchado.
- **REQ-06:** El drenaje del tap maestro permanece activo durante captura, independientemente de `durationStream` listeners.

### 3.2 Casos de Borde y Condiciones de Error

- La suscripción puede empezar o terminar entre eventos; cada callback revisa `hasListener` en el momento de emitir.
- Un puerto destino sin controlador o sin suscriptores no recibe trabajo de escalado.
- Si source y destino se escuchan, se conserva el evento source y se deduplica cada destino según el comportamiento existente.
- Las llamadas posteriores a `dispose` no publican eventos.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

`SignalBus` mantiene las mismas entidades y reglas de conexión. El gating usa el estado observable del `StreamController` sin añadir contratos o dependencias.

### 4.2 Capa de Infraestructura / Datos

Los servicios de entrada, transporte y captura consultan `hasListener` en sus puntos de publicación. El drenaje PCM maestro continúa con su temporizador de infraestructura, separado de los streams visuales.

### 4.3 Capa de Presentación

No hay cambios de widgets ni de estado visual; los suscriptores actuales reciben los mismos eventos mientras están conectados.

## 5. Criterios de Rendimiento y Benchmarking

- Evitar un `AudioPcmFrame` completo por bloque cuando ninguna salida se consume.
- Evitar escalados y copias por puerto sin listeners.
- Mantener las cadencias actuales con consumidores activos y cero busy-waiting.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Probar entrada PCM sin listeners y con listeners individuales/combinados.
- [ ] Probar streams de transporte/amplitud y duración sin listeners y durante actividad.
- [ ] Probar SignalBus directo/broadcast con destinos escuchados y silenciosos, incluida deduplicación.
- [ ] Ejecutar `flutter analyze`, pruebas focalizadas, LOC, formato y CI completo.

## 7. Referencias Técnicas y Bibliografía

1. API Dart `StreamController.broadcast` y propiedad `hasListener`.
2. `lib/core/audio/domain/audio_pcm_frame.dart`.
3. `lib/core/audio/infrastructure/studio_master_capture_service.dart`.
