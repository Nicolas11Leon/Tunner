# Expediente 1523: cinco bloques seguidos sin señal en la mezcla continua de dos platos

## Metadatos del Expediente

- **Issue:** [#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523)
- **Épica, fase y carril:** [TP23-E04 (#1504)](https://github.com/Nicolas11Leon/Tunner/issues/1504) · EST Fase 0 · Carril DJ
- **Tipo:** Fallo
- **Estado:** Pruebas
- **PR:** [#1634](https://github.com/Nicolas11Leon/Tunner/pull/1634)
- **ADR y casos de uso relacionados:** [ADR 0237](../../04_adrs/0237_native_miniaudio_pull_graph_engine.md) (motor nativo y grafo determinista), [ADR 0241](../../04_adrs/0241_audio_graph_effects_and_dj_dsp.md) (efectos de los platos), [UC 150](../../02_use_cases/150_uc_dj_deck_dsp_chain_stems_filter_and_delay.md). No hay ADR nuevo: el cambio hace cumplir lo que ya decide el ADR 0237.

---

## 1. Plan

- **Qué problema tiene el usuario:** quien mantiene Tunner no puede fiarse de la CI. La prueba de mezcla continua de dos platos falla al azar, unas veces sí y otras no con el mismo código, y tapa los fallos reales de su grupo.
- **Qué cambiará:** la prueba dará siempre el mismo resultado. Si alguien vuelve a pintar el mismo grafo desde dos sitios a la vez, el motor lo rechazará con un código de error en lugar de devolver audio dañado.
- **Qué no se va a tocar:** el umbral de silencio (RMS inferior a 0,00001 en cinco bloques seguidos), la duración de la prueba, los filtros, el limitador, los efectos de los platos ni la forma en que la app abre el dispositivo de sonido.
- **Hecho cuando:**
  - se conoce el primer bloque que se desvía y qué hilo lo provoca, con posiciones, bucles, ganancia, tiempos y pérdidas por bloque;
  - los platos A y B aislados y la mezcla salen idénticos muestra a muestra en ejecuciones repetidas, en frío y con otras pruebas a la vez;
  - una prueba falla si el servicio de platos vuelve a abrir el dispositivo sin permiso;
  - la prueba original pasa sin cambiar su umbral.

## 2. Análisis

### Estado actual y causa

Dos hilos pintan el mismo grafo a la vez. Uno es la prueba, que pide bloques sin esperar. El otro es el dispositivo de sonido, que se abre sin que nadie lo pida.

1. La prueba construye `DjDeckAudioService(graphEngine: graph)` y no pasa `allowDuplexHardware`, que por defecto es `false`.
2. Como no recibe motor de audio, el servicio crea uno propio: `NativeStudioAudioEngine(nativeEngine: resolvedGraph)`, en `lib/features/dj_console/data/dj_deck_audio_service.dart:92`. No le traslada `allowDuplexHardware`.
3. Desde el [PR #1173](https://github.com/Nicolas11Leon/Tunner/pull/1173) (`213fd879`, 18 de diciembre de 2026) ese constructor abre el dispositivo de reproducción por su cuenta: `lib/features/audio_synthesizer/data/native_studio_audio_engine.dart:565`. Antes solo lo abría al reproducir.
4. En el runner de CI no hay tarjeta de sonido. miniaudio prueba PulseAudio, ALSA y JACK, y acaba en su dispositivo nulo, que también tiene un hilo propio y pide un bloque cada 23 ms.
5. `tunner_engine_render_block_planar` (`native/engine/tunner_audio_engine_clips.c:465`) no comprueba si el dispositivo está en marcha. La ruta de exportación sí lo hace y devuelve `-4` (`native/engine/tunner_audio_engine_offline.c:161`).

El grafo guarda estado entre muestras: posición de cada plato, filtros recursivos, rampas y limitador. Con dos hilos a la vez ese estado se mezcla. ThreadSanitizer da 192 avisos de carrera con el dispositivo abierto y ninguno con el dispositivo cerrado. El sitio más repetido es `_fx_biquad_step_stereo` (`native/engine/tunner_dj_fx.c:204-210`), el filtro del ecualizador del plato.

### Primer bloque que se desvía

Ejecución sin tarjeta de sonido, con el código de `qa` en `bc5003dd`. El plato A suena solo; el pico normal es 0,106 y el RMS normal, 0,075.

| Bloque | Tiempo | Avance A / B (cuadros) | Bucle A | Pico del plato A | Envolvente del limitador | RMS |
|---|---|---|---|---|---|---|
| 107 | 0,50 ms | 1024 / 1024 | 0 a 88200 | 0,106 | 1 | 0,0745706 |
| **108** | **0,94 ms** | **2048 / 2048** | 0 a 88200 | **77 000** | **0,00021** | 0,0809848 |
| 109 | 0,49 ms | 1024 / 1024 | 0 a 88200 | 38 500 | 0,00022 | 0,0157481 |
| 110 | 0,69 ms | 1024 / 1024 | 0 a 88200 | 0,106 | 0,00023 | 0,0000002 |
| 114 | 0,49 ms | 1024 / 1024 | 0 a 88200 | 0,106 | 0,00024 | 0,0000003 |

- En el bloque 108 los dos platos avanzan el doble de lo pedido: otro hilo ha pintado un bloque a la vez.
- El filtro compartido se desboca y el pico sube a 77 000. El limitador baja la ganancia unos 74 dB para contenerlo.
- Dos bloques después la señal del plato vuelve a ser normal, pero el limitador sigue cerrado. Eso es el silencio que detecta la prueba. En esta ejecución duró 96 bloques; en otra, 3 831.
- No faltan datos en ningún bloque: los 132 300 cuadros de cada plato siguen cargados, el bucle no cambia, las generaciones son 0 (los platos leen de memoria, no de disco) y no se pierden órdenes ni captura.

### Repeticiones

| Condición | Ejecuciones | Fallan | Distintas de la referencia |
|---|---|---|---|
| CI de GitHub antes del PR #1173, del 15 al 17 de diciembre | unas 260 | 0 | sin dato |
| CI de GitHub desde el PR #1173 | 149 | 34 | sin dato |
| Local, dispositivo nulo abierto, cuatro procesos a la vez | 72 | 9 | todas |
| Local, dispositivo cerrado, cuatro procesos a la vez | 40 | 0 | 0 |

En CI el bloque que falla cambia cada vez: 29, 133, 205, 1255, 3443, 5115. El bloque 29 del issue es uno más.

Platos aislados y mezclados, 20 s de audio por ejecución:

| Condición | Dispositivo | Plato A | Plato B | Mezcla |
|---|---|---|---|---|
| Arranque en frío, 6 ejecuciones por celda | abierto | 6 de 6 distintas | 6 de 6 distintas | 6 de 6 distintas |
| Arranque en frío, 6 ejecuciones por celda | cerrado | 0 distintas | 0 distintas | 0 distintas |
| Cuatro procesos a la vez, 24 por celda | abierto | 24 de 24 distintas | 24 de 24 distintas | 24 de 24 distintas |
| Cuatro procesos a la vez, 24 por celda | cerrado | 0 distintas | 0 distintas | 0 distintas |

Con el dispositivo cerrado, la mezcla es además la suma de los dos platos aislados desde el bloque 1.

### Conclusión

El origen está en el arnés: el servicio de platos abre un dispositivo que la prueba no pidió. El grafo, con un solo hilo, da siempre el mismo resultado. El motor contribuye porque acepta en silencio un segundo hilo. WSOLA no interviene.

En la app no pasa: `lib/app/studio_composition_root.dart:405` entrega su propio motor al servicio de platos, y ningún código de `lib/` pide bloques mientras el dispositivo suena.

- **Piezas ya escritas que se pueden aprovechar:** el parámetro `autoStartDuplex` de `NativeStudioAudioEngine`, que `AudioSynthesizerService` ya usa así, y el código `-4` de la exportación.
- **Drivers:** `qa` tiene que estar en verde para poder protegerla (EST-005). El ADR 0237 promete un grafo comprobable bit a bit en CI sin tarjeta de sonido.
- **Killers:**
  - *Que otra prueba dependa del dispositivo abierto.* Señal: falla al añadir el rechazo. Se comprobó con un aviso temporal en el motor: de las 15 pruebas que piden bloques, solo esta lo hacía con el dispositivo en marcha.
  - *Que la app dejara de sonar.* Señal: `isDuplexRunning` falso al arrancar. La app no pasa por el camino que cambia.

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| Que el servicio de platos respete `allowDuplexHardware` | Quita la causa donde nace; una línea | Nada | Elegida |
| Que el motor rechace con `-4` un bloque pedido con el dispositivo en marcha | El error se ve en el primer bloque y siempre igual | Un código de error más que atender | Elegida, junto a la anterior |
| Pasar a la prueba un motor con el dispositivo cerrado | No toca `lib/` | La siguiente prueba tropieza con lo mismo | Descartada |
| Un cerrojo en el grafo | Admitiría dos hilos | Bloquea el hilo de audio, prohibido por ADR 0237 | Descartada |
| Subir el umbral o repetir la prueba | Verde inmediato | Oculta el fallo; el issue lo prohíbe | Descartada |

## 3. Diagramas

Antes del cambio:

```mermaid
sequenceDiagram
    participant P as Prueba
    participant S as DjDeckAudioService
    participant E as NativeStudioAudioEngine
    participant G as Grafo nativo
    participant D as Hilo del dispositivo nulo
    P->>S: crear con el grafo, sin permiso de dispositivo
    S->>E: crear motor propio
    E->>G: startPlayback
    G->>D: arranca
    loop cada bloque
        P->>G: renderBlock
        G-->>P: 0
    end
    loop cada 23 ms
        D->>G: render del mismo grafo
    end
    Note over G: filtros y limitador compartidos por dos hilos
```

Después del cambio:

```mermaid
flowchart TD
    A[DjDeckAudioService crea su motor] --> B{allowDuplexHardware}
    B -- false --> C[Dispositivo cerrado]
    B -- true --> D[Dispositivo abierto]
    C --> E[renderBlock pinta y devuelve 0]
    D --> F[renderBlock devuelve -4 y no toca el grafo]
```

## 4. Implementación

- **Qué se cambió y dónde:**
  - `lib/features/dj_console/data/dj_deck_audio_service.dart`: el motor que el servicio crea por su cuenta recibe `autoStartDuplex: allowDuplexHardware`. Sin permiso, el dispositivo queda cerrado.
  - `native/engine/tunner_audio_engine_clips.c`: `tunner_engine_render_block_planar` devuelve `-4`, sin tocar el grafo, si el dispositivo está en marcha. El código queda descrito en `tunner_audio_engine.h`.
  - `lib/features/audio_synthesizer/data/native_audio_engine_pcm.dart`: `renderBlockInterleaved` rechaza el mismo caso en Dart, porque su función nativa es la que usa el dispositivo.
  - `test/features/dj_console/dj_continuous_mix_e2e_test.dart`: comprueba en cada bloque que nadie más ha pintado el grafo y, si falla, imprime los doce últimos bloques con posición, picos, limitador, tiempo y pérdidas. El umbral de silencio y la duración no cambian.
- **Qué fue distinto al plan, y por qué:** el rechazo se añadió también a la variante intercalada. No estaba previsto, pero llama a otra función nativa y habría quedado un camino abierto.
- **Constantes nuevas y su justificación:**
  - `-4` no es nuevo: es el código que ya da la exportación sin conexión en el mismo caso.
  - `1e-6` es la diferencia admitida entre la mezcla y la suma de los dos platos. Son ocho veces la resolución de un número de 32 bits cercano a 1 (1,2e-7), margen para las sumas del grafo.
  - Las pasadas de 8 s dan cuatro vueltas al bucle de cada plato, de unos 2 s.
- **Cómo volver atrás si falla:** revertir el commit `d80c03ff`. No cambia datos guardados ni ajustes.

## 5. Pruebas

| Prueba | Antes del cambio | Después del cambio | Dónde está |
|---|---|---|---|
| Mezcla continua de dos platos, 120 s de audio | Falla 34 de 149 veces en CI y 9 de 72 en local con cuatro procesos | Pasa 20 de 20 en local con cuatro procesos | `test/features/dj_console/dj_continuous_mix_e2e_test.dart` |
| Plato A, plato B y mezcla: cuatro pasadas idénticas, y mezcla igual a la suma | Falla siempre: el dispositivo está abierto. Sin esa comprobación, difiere en el bloque 13 | Pasa | El mismo archivo |
| El servicio de platos solo abre el dispositivo con permiso | Falla: lo abre una vez sin permiso | Pasa: cero sin permiso, una con permiso | `test/features/dj_console/dj_deck_audio_service_test.dart` |
| El motor rechaza un segundo hilo | Falla: pinta y devuelve 0 | Pasa: devuelve -4 | `test/features/audio_synthesizer/native_audio_engine_pcm_boundary_test.dart` |
| ThreadSanitizer sobre el mismo grafo | 192 avisos con el dispositivo abierto | 0 avisos con el dispositivo cerrado | Programa en C, no se guarda en el repositorio |
| Reglas de tiempo real del motor (`check_realtime.sh` y `check_realtime_binaural.sh`) | No se ejecutó | Pasan | `native/engine/tests/` |

La prueba de la mezcla fallaba al azar. Las dos nuevas de los platos y del motor fallan siempre que vuelve el error, así que una sola ejecución de CI ya lo detecta.

Se comprobó quitando cada parte por separado: sin el cambio del servicio fallan la mezcla, los platos aislados y la prueba del permiso; sin el rechazo del motor falla la prueba del segundo hilo.

Puerta de calidad completa en local, sin tarjeta de sonido:

| Comprobación | Resultado |
|---|---|
| Análisis, formato, tamaño de archivos y guiones de CI | Sin avisos |
| Cobertura | 88,97 % (mínimo 70 %) |
| Grupo 0 | 897 pasan, 3 fallan: las dos de iconos ([#1530](https://github.com/Nicolas11Leon/Tunner/issues/1530)), que ya fallan en `qa`, y una de tiempo |
| Grupo 1 | 872 pasan, 0 fallan |
| Grupo 2, el de los platos | 918 pasan, 1 falla: una de tiempo |
| Grupo 3 | 2253 pasan, 1 falla: la del registrador ([#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531)), que ya falla en `qa` |

Las dos de tiempo son `us_5_3_media_vault_playback_and_persistence_test.dart`, que espera 250 ms fijos, y `us_fs_02_fast_polyphonic_song_transcription_test.dart`, que exige menos de 800 ms. Fallaron con los cuatro grupos a la vez en un solo ordenador. Solas pasan tres de tres veces y no usan el código que cambia.

Ejecuciones repetidas del grupo de los platos, `Test Shard (2/4)`, en la CI del [PR #1634](https://github.com/Nicolas11Leon/Tunner/pull/1634):

| Ejecución | Resultado | Las dos pruebas de la mezcla |
|---|---|---|
| [1](https://github.com/Nicolas11Leon/Tunner/actions/runs/52180750204/job/161358929371) | 907 pasan, 0 fallan | Pasan |
| [2](https://github.com/Nicolas11Leon/Tunner/actions/runs/52180750204/job/161361429738) | 907 pasan, 0 fallan | Pasan |
| [3](https://github.com/Nicolas11Leon/Tunner/actions/runs/52180750204/job/161363592437) | 907 pasan, 0 fallan | Pasan |
| [4](https://github.com/Nicolas11Leon/Tunner/actions/runs/52205922141/job/161439729390) | 906 pasan, 1 falla: la de acordes, `chord_truth_corpus_test.dart` | Pasan |

La prueba de acordes ya fallaba de vez en cuando: 4 de las 427 ejecuciones completas de CI del 1 al 21 de diciembre de 2026. Entrega el acorde una sola vez, y el detector de altura descarta los bloques de sonido que esperan más de 45 ms. Con ocho arranques en frío a la vez falla 14 de 28 veces, siempre con 4 o 5 de sus 6 bloques descartados. No usa el código que cambia y no se corrige aquí.

Con los arreglos de los PR [#1634](https://github.com/Nicolas11Leon/Tunner/pull/1634), [#1635](https://github.com/Nicolas11Leon/Tunner/pull/1635), [#1636](https://github.com/Nicolas11Leon/Tunner/pull/1636) y [#1637](https://github.com/Nicolas11Leon/Tunner/pull/1637) juntos, la puerta completa pasa en local: los cuatro grupos suman 4957 pruebas sin fallos, la cobertura es del 89,00 % y pasan los cuatro archivos de integración.

- **Comprobado en la app:** no. La app entrega su propio motor al servicio de platos y no pasa por el camino que cambia.
- **Comprobado al oído, si hay sonido:** no aplica: el cambio no altera lo que suena.
- **Lo que no se probó:** una tarjeta de sonido real; las ejecuciones locales usan el dispositivo nulo, como CI. Android, macOS y Windows tampoco.

### Hallazgo aparte: el tempo y los efectos no llegan a los platos

La prueba cambia el tempo de los platos, pero el cambio no se oye. El motor solo crea el cambio de tempo, el bloqueo de tono, el delay y los Beat FX para las cuatro primeras pistas (`TUNNER_ENGINE_DJ_FX_TRACKS`, en `native/engine/tunner_audio_engine_internal.h:49`). Los platos usan las pistas 7 y 8 desde el [PR #609](https://github.com/Nicolas11Leon/Tunner/pull/609), del 7 de diciembre de 2026.

Medido con un tono de 440 Hz en `bc5003dd`:

| Pista | Tono con tempo 1,25 sin bloqueo | Mayor diferencia al activar bloqueo de tono, delay y Beat FX |
|---|---|---|
| 0 | 550 Hz | 0,182, 0,035 y 0,028 |
| 7 y 8, las de los platos | 440 Hz, sin cambio | 0, 0 y 0 |

No causa el silencio de este issue ni se corrige aquí.

## 6. Arreglos

| Fecha | Fallo | Causa | Arreglo | Prueba que evita que vuelva |
|---|---|---|---|---|
| Sin fallos hasta ahora | | | | |

## 7. Cierre

- [x] Se cumplen todos los puntos de «Hecho cuando».
- [ ] CI está en verde.
- [ ] Una persona lo usó en la app.
- [x] Los textos nuevos están en español e inglés. No aplica: no hay textos de interfaz nuevos.
- [x] No queda ninguna pieza terminada sin conectar.
- [x] Los documentos relacionados están actualizados.
