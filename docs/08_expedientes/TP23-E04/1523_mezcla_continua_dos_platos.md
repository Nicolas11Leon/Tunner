# Expediente 1523: cinco bloques seguidos sin señal en la mezcla continua de dos platos

## Metadatos del Expediente

- **Issue:** [#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523)
- **Épica, fase y carril:** [TP23-E04 (#1504)](https://github.com/Nicolas11Leon/Tunner/issues/1504) · EST Fase 0 · Carril DJ
- **Tipo:** Fallo
- **Estado:** Análisis
- **PR:** pendiente de abrir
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

*Pendiente: se completa al terminar el código.*

## 5. Pruebas

*Pendiente: se completa con los resultados.*

## 6. Arreglos

*Pendiente: se completa si aparece un fallo durante la revisión.*

## 7. Cierre

- [ ] Se cumplen todos los puntos de «Hecho cuando».
- [ ] CI está en verde.
- [ ] Una persona lo usó en la app.
- [ ] Los textos nuevos están en español e inglés.
- [ ] No queda ninguna pieza terminada sin conectar.
- [ ] Los documentos relacionados están actualizados.
