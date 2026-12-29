# Expediente 1638: que el tempo y los efectos se oigan en los platos DJ

## Metadatos del Expediente

- **Issue:** [#1638](https://github.com/Nicolas11Leon/Tunner/issues/1638) (EST-088)
- **Épica, fase y carril:** [EST-E02 (#1537)](https://github.com/Nicolas11Leon/Tunner/issues/1537) · EST Fase 0 · Carril DJ
- **Tipo:** Fallo
- **Estado:** Pruebas
- **PR:** [#1645](https://github.com/Nicolas11Leon/Tunner/pull/1645)
- **ADR y casos de uso relacionados:** [ADR 0365](../../04_adrs/0365_tempo_tono_y_efectos_en_los_platos_dj.md) (nuevo), [ADR 0241](../../04_adrs/0241_audio_graph_effects_and_dj_dsp.md), [UC 150](../../02_use_cases/150_uc_dj_deck_dsp_chain_stems_filter_and_delay.md), [UC 151](../../02_use_cases/151_uc_dj_trim_gain_key_sync_and_split_cue.md), [UC 226](../../02_use_cases/226_uc_effects_and_dj_audio_graph.md)

---

## 1. Plan

- **Qué problema tiene el usuario:** mueve el tempo, la sincronización, el bloqueo de tono, la tonalidad, el delay o un Beat FX y la canción suena igual. No puede mezclar dos canciones de distinto tempo.
- **Qué cambiará:** esos mandos cambian el sonido de los dos platos. La canción suena entera a cualquier tempo de 0,5 a 2. Lo que suena coincide con lo que enseña la pantalla.
- **Qué no se va a tocar:** el ecualizador, el filtro, el limitador, los mandos de la consola ni su aspecto. Tampoco el algoritmo de estirado: se conserva WSOLA con sus mismos parámetros.
- **Hecho cuando:**
  - en los platos A y B, el tempo, la sincronización, el bloqueo de tono, la tonalidad, el delay y cada Beat FX cambian el sonido, medido en las pistas que usa la consola;
  - una canción de cinco minutos suena entera, sin silencios ni cortes, con tempos de 0,5 a 2, con bloqueo y sin él;
  - las pruebas nuevas fallan con el código actual y pasan con el arreglo;
  - una persona mezcla en la app dos canciones de distinto tempo y lo confirma de oído.

## 2. Análisis

### Estado actual y causa

**En el motor**

1. Los efectos se crean solo para las pistas 0 a 3 (`native/engine/tunner_audio_engine.c:143`, límite en `tunner_audio_engine_internal.h:49`). Los platos usan la 7 y la 8 (`lib/features/dj_console/data/dj_deck_audio_service.dart:39-40`).
2. Las órdenes de delay y Beat FX a una pista sin esos efectos se descartan sin aviso (`tunner_audio_engine_graph.c:338`, `:354` y `:369`). La de tempo se guarda, pero no hay quien la aplique.
3. Donde sí hay efectos, cambiar el tempo acaba cortando el sonido. Cada bloque pide 64 muestras de más con bloqueo (`tunner_audio_engine_mix.c:277`) y 32 sin él (`:308`). El sobrante llena el búfer y pisa lo que falta por sonar.
4. Con el bloqueo puesto, la tonalidad no se usa: la rama de WSOLA solo recibe el tempo (`tunner_audio_engine_mix.c:275-305`). Sin bloqueo, la tonalidad multiplica también la velocidad (`:306-307`).
5. Saltar a otra posición no vacía el estirador ni el remuestreador (`tunner_audio_engine.c:632-652`). Suenan restos de la posición anterior.

Medidas con el código actual, tono de 440 Hz y pista 0:

| Bloque | Tempo | Bloqueo | Último sonido, de 8 s | Primer corte |
|---|---|---|---|---|
| 256 | 1,25 | no | 0,69 s | 0,63 s |
| 256 | 1,05 | no | 0,68 s | 0,63 s |
| 256 | 1,25 | sí | llega al final | 1,68 s |
| 256 | 1,05 | sí | llega al final | 1,57 s |
| 1024 | 1,25 | no | 2,74 s | 1,86 s |
| 1024 | 1,05 | sí | llega al final | 4,69 s |

En la pista 7, el plato A, un tempo de 1,25 deja el tono en 440 Hz: no actúa.

Quitar los márgenes no basta. Con ese único cambio y bloques de 256, a tempo 1,05 sin bloqueo hay cortes desde los 101,6 s y silencio desde los 108,7 s. A 0,93 con bloqueo hay cortes desde los 79,5 s.

**En la consola**

Al arreglar el motor se oirían seis fallos que hoy no se notan. En todos, el motor recibe algo distinto de lo que enseña la pantalla:

| Fallo | Dónde | Qué se oiría |
|---|---|---|
| Tocar el jog quita el bloqueo elegido y la tonalidad | `setDeckPlaybackRate` manda siempre bloqueo puesto y tonalidad 0 (`dj_deck_audio_service.dart:400-409`). Lo usan `applyJogDelta` y `endScratch` (`dj_vm_deck_transport_controller.dart:198` y `:123`) | Tras un toque, la canción cambia de tono |
| Cargar una canción no manda sus valores | La pantalla vuelve a tempo 1 sin tonalidad (`dj_performance_orchestrator.dart:225-236`), pero la carga solo envía los volúmenes (`dj_vm_track_loader_controller.dart:73`, `:199`, `:301`, `:448` y `:541`) | La canción nueva suena con el tempo de la anterior |
| La mezcla automática no manda el tempo ni los graves | `advanceAutomix` cambia los dos (`dj_performance_actions.dart:700-734`). El temporizador solo envía volúmenes (`dj_vm_ticker_telemetry_controller.dart:95-99`) | La pantalla iguala los tempos y el sonido no |
| El eco dura un 8 % menos que el pulso | La duración se calcula a 44 100 Hz (`dj_vm_context.dart:375-378`) y el motor trabaja a 48 000 | El eco se adelanta a la canción |
| El eco no sigue al tempo desde el teclado ni desde un controlador MIDI | Esos caminos mandan el tempo sin los efectos (`dj_vm_hardware_input_controller.dart:549-558`, `dj_vm_midi_controller.dart:214-229`) | El eco se queda en el tempo anterior |
| Cambiar la duración del eco da un chasquido | El punto de lectura salta de golpe (`tunner_dj_fx.c:483-490` y `_process_echo` en `tunner_dj_beat_fx.c`) | Un clic en cada paso del tempo con el eco puesto |

### Piezas ya escritas que se pueden aprovechar

- El estirador WSOLA y el remuestreador ya guardan su estado entre bloques. Se conservan los dos.
- `_tunner_pcm_ring_sync_generation` ya sabe cuándo un archivo ha saltado de posición (`tunner_audio_engine_graph.c:460`).
- `scratch_track_l` y `scratch_track_r` están reservados en el motor y nadie los usa. Sirven de búfer entre las dos etapas.
- `check_realtime.sh` ya vigila que el hilo de audio no reserve memoria ni use cerrojos.

### Drivers

- Mezclar dos tempos es la función básica de una consola DJ.
- El hilo de audio no puede reservar memoria ni esperar.
- La pantalla calcula posición, BPM, bucles y sincronización solo con el tempo.
- El coste cuenta: el remuestreador actual gasta de 1 550 a 1 730 ns por muestra, entre un 7 y un 8 % de un núcleo por plato.

### Killers

| Killer | Señal | Respuesta |
|---|---|---|
| Un ajuste de muestras mal calculado vuelve a acumular o a cortar al cabo de minutos | El resultado cambia con el tamaño de bloque | Prueba que exige salida idéntica con cuatro tamaños de bloque, y prueba de cinco minutos |
| El archivo no llega a tiempo a tempo 2 | Huecos de silencio con canciones en disco | Prueba con archivo real a tempo 2. Si falla, se agranda el anillo del archivo |
| Cambia el sonido de quien no usa el tempo | Una pista con tempo 1 deja de ser idéntica | Prueba muestra a muestra con tempo 1 |
| El sonido nuevo pasa las pruebas y no gusta al oírlo | La persona que escucha lo rechaza | El issue no se cierra sin esa escucha |

### Alternativas

Las de arquitectura están en el [ADR 0365](../../04_adrs/0365_tempo_tono_y_efectos_en_los_platos_dj.md): dónde viven los efectos, qué hace la tonalidad, cómo se evitan los cortes y qué filtro se usa. Las de la consola:

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| **El puerto recibe la duración del eco en segundos** | Cada reproductor la convierte con su propia frecuencia. El error de 44 100 frente a 48 000 no puede volver | Cambia la firma de `setDeckDelay` y su doble de pruebas | Elegida |
| Pasar la frecuencia del motor a la consola | La firma no cambia | La pantalla sigue haciendo cuentas de audio | Descartada |
| **El servicio recuerda bloqueo y tonalidad de cada plato** | Cambiar la velocidad ya no toca lo demás, lo pida quien lo pida | Dos valores más por plato | Elegida |
| Que cada llamada mande los tres valores | Sin estado nuevo | El siguiente que lo olvide repite el fallo | Descartada |
| **Mandar tempo y efectos en un solo punto** | Teclado, MIDI, ratón, carga y mezcla automática usan el mismo camino | Alguna orden repetida con el mismo valor | Elegida |

## 3. Diagramas

### Qué muestras pide la cadena

```mermaid
flowchart TB
    A["Hacen falta N muestras de salida"] --> B{"¿Ha saltado<br/>de posición?"}
    B -- "sí" --> V["Vaciar las dos etapas"]
    B -- "no" --> C
    V --> C["Remuestreador: ¿cuántas<br/>me faltan para N?"]
    C --> D["WSOLA: ¿cuántas me faltan<br/>para esas?"]
    D --> E["Leer de la canción<br/>exactamente esas"]
    E --> F["Estirar"]
    F --> G{"¿Suficientes?"}
    G -- "no" --> D
    G -- "sí" --> H["Remuestrear"]
    H --> I{"¿N completas?"}
    I -- "no" --> C
    I -- "sí" --> J["Ecualizador, filtro, delay y Beat FX"]
```

### Cambio de tempo desde cualquier mando

```mermaid
sequenceDiagram
    participant M as Ratón, teclado, MIDI, jog o mezcla automática
    participant C as Consola (DjVmContext)
    participant S as DjDeckAudioService
    participant E as Motor, pista 7 u 8

    M->>C: cambia el tempo del plato
    C->>S: tempo, bloqueo y tonalidad del plato
    S->>E: una sola orden con los tres valores
    C->>S: duración del eco y pulso del Beat FX
    S->>E: duración en muestras a la frecuencia del motor
    Note over E: Desde el siguiente bloque: estirar y remuestrear
    Note over E: El eco pasa a su nueva duración con un cruce de 5 ms
```

## 4. Implementación

### Motor (`native/engine/`)

| Archivo | Cambio |
|---|---|
| `tunner_audio_engine_time_pitch.c` y `.h` (nuevos) | La cadena de estirado y remuestreo: estado por pista, vaciado al saltar de posición y entrada sin salto con las últimas 16 muestras |
| `tunner_audio_engine_mix.c` | Las dos ramas anteriores se sustituyen por una llamada a la cadena |
| `tunner_audio_engine.c`, `tunner_audio_engine_internal.h` | Efectos para las pistas 7 y 8; cargar y saltar vacían la cadena |
| `tunner_audio_engine_graph.c`, `tunner_audio_engine.h` | Error `TUNNER_ENGINE_ERR_TRACK_WITHOUT_FX` (-7); cambiar de tipo de fuente vacía la cadena |
| `tunner_resampler.c` | Cuántas muestras faltan, arranque con historia y senos por recurrencia |
| `tunner_wsola.c`, `tunner_dj_fx.h` | Cuántas muestras faltan; razones de 0,25 a 4 |
| `tunner_dj_fx.c`, `tunner_dj_beat_fx.c`, `.h`, `tunner_dj_fx_internal.h` | Cruce de 5 ms al cambiar la duración del delay o del eco |
| `CMakeLists.txt`, `hook/build.dart` | Compilan el archivo nuevo |

### Consola (`lib/features/dj_console/`)

- El servicio recuerda bloqueo y tonalidad de cada plato: cambiar la velocidad ya no los toca.
- El puerto recibe la duración del eco en segundos y el servicio la convierte con la frecuencia del motor.
- Cargar una canción, abrir la consola, cada paso de la mezcla automática y cancelarla mandan el estado del plato. También la tecla de reiniciar tempo, soltar el jog y cambiar la cuadrícula.
- Cada orden rechazada por el motor deja un aviso, una sola vez por orden, plato y código.
- Sin motor nativo se conserva el comportamiento anterior.

| Cambio | Ya lo mandaba | No lo mandaba y se corrigió |
|---|---|---|
| Tempo | Ratón, sincronizar, reloj maestro, teclas de subir, bajar y sincronizar, MIDI | Tecla de reiniciar tempo, cargas, mezcla automática, soltar el jog |
| Bloqueo y tonalidad | Botón de bloqueo y ajuste de tonalidad | Jog (los borraba), cargas, mezcla automática |
| Ecualizador y filtro | Sus mandos | Cargas y graves de la mezcla automática |
| Delay y Beat FX | Sus mandos y el tempo por ratón | Tempo por teclado, MIDI, jog y mezcla; cargas; cuadrícula |

### Qué fue distinto al plan

- **Cambiar la tonalidad no cambia nunca el tempo**, con bloqueo o sin él. Antes, sin bloqueo, la tonalidad aceleraba o frenaba la canción. Ver el ADR 0365.
- El plan no nombraba la tecla de reiniciar tempo, la cuadrícula ni el crossfader como forma de cancelar la mezcla automática.
- La prueba larga llama a la cadena sin el resto del motor y reparte un hilo por tempo. Recorriendo el motor entero tardaba demasiado; ese camino lo cubre la prueba corta.
- Las pruebas del motor quedaron en tres archivos para respetar el límite de 700 líneas.

### Coste

La tabla completa está en la [DOC A2-US-4.8](../../03_technical_specifications/DOC_A2_US_4_8_effects_and_dj_audio_graph.md), sección 4.3. Un bloque a tempo 1,05 pasa de 1815 a 483 ns por muestra sin bloqueo y de 246 a 470 ns con bloqueo. A tempo 1 pasa de 161 a 164 ns.

### Visto y no arreglado

Medido, y ya pasa en `qa`:

- Pausar un plato solo lo silencia: la canción sigue avanzando. Tras 1,5 s de música y 4 s de pausa se reanuda en el segundo 6, y la pantalla no lo refleja.
- Un WAV de 44 100 Hz cargado desde memoria suena un 8,8 % más rápido y agudo. Los archivos de disco suenan bien.
- El ritmo de muestra puede sustituir a una canción cargada nada más abrir la consola.
- Cargar una canción de memoria justo después de parar una de disco puede dejar el plato mudo hasta la siguiente carga. Parar deja en cola la orden de quitar la fuente, y cargar la pone sin pasar por la cola. Ocurre si el hilo de audio no procesa ningún bloque entre las dos llamadas.

Leído en el código, sin ejecutar:

- Empezar la mezcla automática marca los dos platos como sonando, pero nadie llama a `playDeck`.
- Cargar sobre un plato que sonaba deja la pantalla en pausa y el servicio sigue creyendo que suena.
- Los stems no llegan al motor: el puerto no tiene orden para ellos.
- El pulso del Beat FX se limita a 40–240 BPM.
- Sin motor nativo y sin bloqueo, el jog manda la velocidad sin la tonalidad mientras dura el toque.
- Los avisos cubren el rechazo que devuelve la llamada, no el de una orden que el hilo de audio descarte después.
- Poner una fuente senoidal o por retrollamada no vacía la cadena. Esas fuentes no pasan por ella y los platos no las usan.
- El delay no pasa de 65 535 muestras (1,37 s a 48 000 Hz).

## 5. Pruebas

Resultados del 28 y 29 de diciembre de 2026.

| Prueba | Con el código anterior | Con el arreglo |
|---|---|---|
| `time_pitch_test.c`: platos, tempo, tono, bloques, saltos, archivo, cambio de canción | 114 fallos. El cambio de canción no falla: sin la cadena no quedaban restos | Pasa |
| `time_pitch_long_test.c`: cinco minutos, tempos 0,5 a 2 | 16 fallos, 154 s de procesador (con la versión anterior de la prueba, que recorría el motor entero) | Pasa; unos 24 s de reloj en cuatro núcleos |
| `time_pitch_dsp_test.c`: remuestreador y eco | 4 fallos: el eco salta 0,29 con una cota de 0,0098 | Pasa |
| `dj_deck_controls_audible_test.dart`: lo que se oye en los platos A y B | 4 de 4 fallan | 4 pasan |
| `dj_deck_engine_sync_test.dart`: lo que la consola manda al motor | 18 de 18 fallan | 18 pasan |
| Pruebas de `dj_console` y `audio_synthesizer` | — | 563 pasan |
| Todas las pruebas de la app, con este cambio unido a los PR 1633 y 1641 a 1644 | — | 5009 pasan, una omitida; cobertura del 89,09 % |
| `flutter analyze --fatal-infos` | — | Sin avisos |

- Las tres pruebas en C pasan con gcc 13.3 y clang 18.1, con y sin las opciones de `hook/build.dart`, con `-Wall -Wextra -Werror`. Con gcc y `-O3`, `miniaudio.h` da un aviso `stringop-overflow` que ya existe en `qa`; solo ese se dejó de tratar como error.
- `check_realtime.sh` y `check_realtime_binaural.sh` pasan: la cadena no reserva memoria ni usa cerrojos en el hilo de audio.
- `rt_quiesce_test` pasa con ThreadSanitizer y con AddressSanitizer y UndefinedBehaviorSanitizer. Este archivo no forma parte de `check_realtime.sh`. `time_pitch_test.c`, que toca canciones de disco con su hilo lector, también pasa con los tres.
- El motor compila sin avisos con gcc y clang y `-Werror`, con el mismo CMake que usa la CI.
- El eco sin cambios de duración es idéntico muestra a muestra a la línea de retardo anterior.
- El error de frecuencia máximo es del 0,0502 % y la variación de nivel del 0,605 %.
- `check_realtime.sh` tarda más con las tres pruebas nuevas: 190 s antes y 265 s después (12 s de ellos detenido por temperatura), en dos núcleos físicos del mismo equipo. El trabajo de CI que lo ejecuta tardaba 3 min 36 s de un máximo de 10.

### Errores provocados

Cada uno se introdujo en una copia del motor.

| Error provocado | Lo detecta | Primer fallo |
|---|---|---|
| (a) Efectos solo en las pistas 0 a 3 | Prueba corta | La pista 7 rechaza la orden |
| (b) El remuestreador pide 32 muestras de más | Prueba corta | Se lee por delante del límite |
| (c) Saltar no vacía la cadena | Prueba corta | Suena la posición anterior |
| (d) La cadena arranca sin historia | Prueba corta | Escalón de 0,056 frente a 0,030 |
| (e) La cadena se apaga al volver a tempo 1 | Prueba corta | Escalón de 0,19 |
| (f) El bloqueo ignora la tonalidad | Prueba corta | 440 Hz en vez de 311 |
| (g) Sin bloqueo no se estira | Prueba corta | La posición no sigue al tempo |
| (h) Las órdenes a pistas sin efectos se aceptan | Prueba corta | Devuelve 0 en vez de -7 |
| (i) La duración del eco salta sin cruce | Prueba de piezas | Escalón de 0,29, cota 0,0098 |
| (j) Un salto de archivo no vacía la cadena | Prueba corta | Suena la posición anterior |
| (k) Se piden 64 muestras de más al estirador | Prueba corta. **La larga no** | Se lee por delante del límite |
| (l) Se pierde una muestra por vuelta | Pruebas corta y larga | Corte y tramos a destiempo |
| (m) Cargar de disco no vacía la cadena | Prueba corta, desde la auditoría | Suena la canción anterior |
| (n) Cargar de memoria no vacía la cadena | Prueba corta | Suena la canción anterior |

La prueba larga no ve el error (k) porque no produce cortes: cada etapa calcula lo que le falta a partir de lo que ya tiene, así que el sobrante se descuenta en la siguiente petición. Lo único que cambia es cuánto se lee por delante, y eso lo acota la prueba corta.

### Comprobado en la app

El 29 de diciembre de 2026, en Linux, con la app compilada en modo release, una pantalla virtual y un altavoz virtual que se graba. La versión nueva llevaba también los demás PR abiertos de la fase 0. Cada plato cargó un tono distinto, a 120 pulsos por minuto.

| Qué se hizo en la pestaña «Consola DJ» | Con `qa` | Con este cambio |
|---|---|---|
| Reproducir los dos platos | Suenan 440 y 660 Hz, a 120 pulsos | Igual |
| Tempo del plato A a +3 % | La pantalla marca +3 % y el sonido sigue a 120 | 123 a 124 pulsos; el tono sigue en 440 Hz |
| Tempo del plato A casi al máximo (+8,8 %) | Sigue a 120 | 130 pulsos; el tono sigue en 440 Hz |
| SYNC en el plato B, con A a +3 % | No se midió | Los dos a 124 pulsos; B sigue en 660 Hz |
| Filtro del plato A al fondo | El tono de A desaparece | Igual |
| Cruce hacia A y hacia B | No se midió | Solo suena ese plato |

### Lo que no se probó

- **Nadie ha escuchado la mezcla.** Queda para una persona.
- El bloqueo de tono, el delay y los Beat FX no se comprobaron en la app. Sus mandos solo están en la consola completa, que se abre desde el rack. Si la pestaña DJ ya está abierta y con música sonando, esa consola bloquea la app. También pasa en `qa` y queda fuera de este issue.
- No se usó una tarjeta de sonido real.
- Solo Linux. La biblioteca no se compiló para otras plataformas.

## 6. Arreglos

Fallos encontrados durante el trabajo, además de los del análisis.

| Fecha | Fallo | Causa | Arreglo | Prueba que evita que vuelva |
|---|---|---|---|---|
| 2026-12-28 | La prueba corta terminaba con la pila rota sobre el motor anterior | La prueba pedía bloques de 5000 muestras a un búfer de 4096 | Se usan los bloques previstos | La propia prueba |
| 2026-12-28 | La cota del eco no distinguía el salto de golpe (0,0166 frente a 0,0258) | Tono de 330 Hz y distancias casi en fase | Tono de 100 Hz y distancias en oposición de fase; se exige que el salto supere la cota diez veces | `time_pitch_dsp_test.c` |
| 2026-12-28 | Con clang y `-O3`, el eco sin cambios no coincidía con la referencia | La referencia era una versión resumida y `-ffast-math` la redondeaba distinto | La referencia es copia literal de la línea anterior | `time_pitch_dsp_test.c` |
| 2026-12-29 | Ninguna prueba veía el error provocado (m). El motor era correcto, pero nada lo vigilaba | Solo se probaba cargar de memoria sobre memoria | Prueba de cargar una canción de disco sobre otra de memoria y de disco | `time_pitch_test.c` |
| 2026-12-29 | El ADR decía que la cadena se apaga siempre al saltar | En una canción de disco se vacía, pero sigue activa. No se nota al oírla | Corregido el ADR | No hace falta |

## 7. Cierre

- [ ] Se cumplen todos los puntos de «Hecho cuando». Falta que una persona mezcle dos canciones y lo confirme de oído.
- [ ] CI está en verde.
- [ ] Una persona lo usó en la app.
- [x] Los textos nuevos están en español e inglés: no hay textos nuevos en la interfaz.
- [x] No queda ninguna pieza terminada sin conectar: cada función nueva se usa desde la consola o desde el motor.
- [x] Los documentos relacionados están actualizados.
