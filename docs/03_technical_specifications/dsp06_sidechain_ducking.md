# DOC-DSP-06-2026-001: Sidechain ducking entre pistas en el grafo C11

- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner

## 1. Resumen ejecutivo

DSP-06 permite que una pista de clave, como voz o micrófono, reduzca temporalmente el nivel de una pista objetivo, como el backing track. El detector, la envolvente y la multiplicación de ganancia corren en el motor C11 local y en proceso; el comportamiento queda deshabilitado para proyectos existentes hasta que la aplicación lo configure.

El motor lee y procesa todas las pistas en buffers preasignados antes de mezclarlas. Así la clave puede tener cualquier índice y el callback no requiere memoria dinámica, bloqueos ni I/O.

## 2. Contexto y fundamento

### 2.1 Planteamiento del problema

El grafo suma pistas a buses, pero no existe una conexión de control entre una pista de voz y otra de acompañamiento. Un control maestro no puede atenuar solo el backing track cuando habla o canta el usuario.

### 2.2 Modelo DSP

El detector mono usa el pico estéreo de la pista clave procesada antes de su fader, pan y mute de salida:

`d[n] = max(|keyL[n]|, |keyR[n]|)`.

La envolvente de ataque y release se actualiza con un filtro exponencial de primer orden:

`a = exp(-1 / (tau * fs))`, `e[n] = a * e[n-1] + (1-a) * d[n]`.

Se usa `tau = attackMs / 1000` cuando `d[n] > e[n-1]`, y `tau = releaseMs / 1000` en caso contrario. La conversión de amplitud a dBFS es `L = 20 * log10(max(e, 1e-6))`; el piso `1e-6` limita el valor de silencio a -120 dBFS.

Para umbral `T` y ratio `R >= 1`, hard-knee, la reducción es:

`GdB = min(0, (T - L) * (1 - 1/R))`; `G = 10^(GdB/20)`.

Si `L <= T` o `R = 1`, `G = 1`. La ganancia se aplica a ambos canales de la pista objetivo antes de ruta y envíos. Los coeficientes se calculan al aplicar el comando, fuera del loop por muestra.

## 3. Especificación funcional

- **REQ-01:** Cada pista objetivo puede habilitar una pista clave diferente; el modo predeterminado es deshabilitado.
- **REQ-02:** Umbral válido: -60 a 0 dBFS; ratio válido: 1:1 a 20:1; ataque: 0.1 a 100 ms; release: 10 a 2000 ms. Los comandos fuera de rango o no finitos se ignoran sin cambiar la configuración activa.
- **REQ-03:** La clave puede preceder o seguir a la pista objetivo en el orden de índices.
- **REQ-04:** El detector lee la señal clave post-efectos y pre-fader/pan/mute; la pista pausada, inactiva o sin fuente entrega silencio al detector.
- **REQ-05:** Autorreferencia e índices fuera de `TUNNER_ENGINE_MAX_TRACKS` no habilitan el efecto.
- **REQ-06:** La reducción afecta ruta principal y envíos de la pista objetivo y conserva imagen estéreo.
- **REQ-07:** La ruta de audio usa solo memoria preasignada, aritmética de tiempo real y número fijo de iteraciones; no usa locks, I/O ni asignaciones.

Los parámetros se inicializan al crear el motor con umbral -18 dBFS, ratio 4:1, ataque 10 ms y release 180 ms. La ruta sidechain se crea deshabilitada.

### 3.1 Casos de borde y errores

Índice inválido, clave igual al objetivo, `NaN`/infinito, ratio menor a 1, tiempos no positivos, fuente pausada/silenciosa y clave de índice posterior. Un comando inválido no altera los parámetros previos; clave silenciosa lleva la envolvente a cero según el release, sin NaN ni discontinuidad abrupta.

## 4. Diseño técnico y arquitectura

### 4.1 Dominio

El contrato funcional y sus rangos viven documentados en este componente. No se añaden dependencias de FFI al dominio Dart.

### 4.2 Datos e infraestructura

C extiende `TunnerTrack` con la ruta de clave, parámetros, envolvente y coeficientes. Dos buffers por pista se alojan en el estado preasignado del motor. La cola de comandos existente transporta ruta, parámetros y tiempos sin cambiar el tamaño/alineación de `TunnerEngineCommand`; Dart publica la API desde el adaptador FFI.

El render primero prepara la señal de cada pista una sola vez, incluyendo time-stretch y efectos; después mezcla por muestra, consultando el buffer clave del mismo frame. Los medidores existentes continúan tomando pico de la señal post-fader/pan como antes.

### 4.3 Presentación

Esta entrega expone el control nativo/data para integración futura con Patchbay. No añade widgets ni cambia la presentación.

## 5. Rendimiento y memoria

Los buffers estéreo completos ocupan `2 * TUNNER_ENGINE_MAX_TRACKS * TUNNER_ENGINE_MAX_BLOCK_FRAMES * sizeof(float)`, actualmente 512 KiB, asignados con el motor y liberados con él. La memoria no depende de duración de pista. El procesamiento es O(TF) y reemplaza el recorrido de mezcla actual por dos recorridos acotados; el número de multiplicaciones de ducking está limitado por pistas y frames. Se verificará el presupuesto con el benchmark/guard C11 del proyecto.

## 6. QA

- [x] Pruebas nativas de reducción, stereo-link, release y comandos inválidos; integración FFI confirma clave de índice posterior y controles.
- [x] Guard realtime confirma ausencia de asignaciones y mutex en callback.
- [x] `flutter analyze` y pruebas Flutter focalizadas/regresiones de audio pasan.
- [ ] CI completa pasa.

## 7. Referencias

- [Issue #653: Sidechain ducking en el grafo C11](https://github.com/Nicolas11Leon/Tunner/issues/653).
- [ADR-0317](../04_adrs/0317_dsp06_sidechain_ducking.md).
- Huovilainen, A. (2004). *Non-linear digital implementation of the Moog ladder filter*. Referencia de suavizado no lineal; este diseño usa envolvente exponencial convencional.
