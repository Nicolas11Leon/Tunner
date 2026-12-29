# Expediente 1639: que cuatro pruebas no fallen porque el equipo esté ocupado

## Metadatos del Expediente

- **Issue:** [#1639](https://github.com/Nicolas11Leon/Tunner/issues/1639) (EST-089)
- **Épica, fase y carril:** [EST-E01 (#1536)](https://github.com/Nicolas11Leon/Tunner/issues/1536) · EST Fase 0 · Carril Plataforma
- **Tipo:** Fallo
- **Estado:** Pruebas
- **PR:** [#1643](https://github.com/Nicolas11Leon/Tunner/pull/1643)
- **ADR y casos de uso relacionados:** [ADR 0221](../../04_adrs/0221_chord_and_chroma_dsp_isolate_fft.md) y [UC 220](../../02_use_cases/220_uc_chord_and_chroma_dsp_isolate_fft.md) (acordes en segundo plano), [ADR 0215](../../04_adrs/0215_heavy_compute_isolate_offload_and_render_caching.md) (trabajo pesado fuera de la interfaz). No hay ADR nuevo: solo cambian las pruebas.

---

## 1. Plan

- **Qué problema tiene el usuario:** cuatro pruebas fallan a veces sin que nadie haya roto nada. Cuando `qa` exija las pruebas en verde, cada fallo así bloqueará un PR sin motivo, y se acabará por no hacer caso de los rojos.
- **Qué cambiará:** la de acordes hará sonar el acorde hasta que el detector lo reconozca, como con un micrófono. La de la bóveda esperará a que ocurra lo que comprueba, no un tiempo fijo. Las dos que miden velocidad contarán el trabajo del procesador, no el reloj de pared.
- **Qué no se va a tocar:** el código de la app. Tampoco el descarte de bloques atrasados del detector, el plazo de 15 segundos de la prueba de acordes ni los límites de 800 ms y 16 ms.
- **Hecho cuando:**
  - la prueba de acordes pasa 40 de 40 veces con ocho arranques a la vez, sin subir su plazo ni cambiar el descarte;
  - sigue fallando si el detector reconoce otro acorde;
  - las otras tres pasan 40 de 40 veces en las mismas condiciones, con sus límites, y siguen fallando si se estropea lo que comprueban.

## 2. Análisis

### Estado actual y causa

| Prueba | Por qué depende de la carga |
|---|---|
| `test/golden_acoustic/chord_truth_corpus_test.dart`, primer caso | Entrega el acorde una sola vez, en seis bloques. El detector descarta a propósito los que esperan más de 45 ms (`pitch_detector_service.dart:432-436` y `:580-586`), porque en directo un dato viejo no sirve. Con el equipo ocupado se pierden casi todos. Después no suena nada más y la espera de 15 segundos no puede acabar bien |
| `test/features/media_vault/us_5_3_media_vault_playback_and_persistence_test.dart` | Espera 250 ms fijos y da por hecho que la mezcla ya se calculó. La mezcla se calcula en otro hilo y puede tardar más. En el caso de la persistencia hay dos esperas fijas de 50 ms |
| `test/features/universal_importer/us_fs_02_fast_polyphonic_song_transcription_test.dart:108` | Mide con un reloj de pared, que también cuenta el tiempo en que el sistema atiende a otros procesos |
| `test/core/performance/a2_us_1_7_heavy_compute_isolate_offload_test.dart:182` | Lo mismo, con un límite de 16 ms |

La de acordes falló en 4 de 427 ejecuciones de CI entre el 1 y el 21 de diciembre de 2026, y otra vez el día 27. Las otras tres fallaron en local con el equipo cargado.

Medida de las dos que miden velocidad, en milisegundos, con un procesador de cuatro núcleos y ocho hilos:

| Qué se mide | Límite | Una sola prueba | Ocho pruebas a la vez (16 medidas) |
|---|---|---|---|
| Transcripción de 60 s, reloj de pared | 800 | 340 | 400 a 743 |
| Transcripción de 60 s, trabajo de su hilo | 800 | 256 | 295 a 446 |
| Lectura del SoundFont, reloj de pared | 16 | 6,2 | 6,0 a 11,3 |
| Lectura del SoundFont, trabajo de su hilo | 16 | 6,2 | 6,0 a 10,8 |

El reloj de pared crece con cada proceso que se añade. El trabajo del hilo sube como mucho a 1,75 veces, porque dos hilos comparten núcleo, y ahí se queda.

- **Piezas ya escritas que se pueden aprovechar:**
  - `_captureConcertA`, del [PR #1637](https://github.com/Nicolas11Leon/Tunner/pull/1637), ya hace sonar una nota hasta que el afinador la lee.
  - `_SpyAudioSynthesizer.waitForPlayedCount`, en `a2_us_1_7_heavy_compute_isolate_offload_test.dart:129`, ya espera a que suene un número de clips.
  - `UniversalScoreImporterService.transcribeAudioToScoreResult` hace la misma transcripción en el hilo que la llama.
- **Drivers:** poder exigir las pruebas en verde en `qa` ([#1550](https://github.com/Nicolas11Leon/Tunner/issues/1550)) y que un rojo signifique siempre algo roto.
- **Killers:**
  - *Que la prueba pase aunque la app esté rota.* Señal: sigue en verde al estropear a propósito lo que comprueba. Respuesta: se estropea cada una y se anota el resultado.
  - *Que el sonido continuo tenga cortes y parezca otro acorde.* Señal: el detector reconoce otra cosa al unir bloques. Respuesta: una sola señal generada de una vez, sin repetir trozos.
  - *Que el reloj del procesador no exista en todos los sistemas.* Señal: la prueba no arranca en Windows. Respuesta: donde no lo haya, se usa el reloj de pared, como hasta ahora.

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| Sonido continuo, espera a la condición y tiempo de procesador | Las pruebas miden la app y no el equipo; no se toca ningún límite | Una ayuda nueva para leer el reloj del procesador | Elegida |
| Subir plazos y límites | Un número en cada archivo | Más carga vuelve a romperlas y dejan pasar código más lento; el issue lo prohíbe | Descartada |
| Quitar el descarte de bloques durante la prueba | La prueba de acordes pasaría siempre | Ya no probaría el detector que usa la app; el issue lo prohíbe | Descartada |
| Repetir la prueba si falla | Sin cambios en las pruebas | Esconde fallos reales que ocurren a veces | Descartada |
| Ejecutar estas cuatro aparte, sin nada más a la vez | No hay competencia dentro de CI | Los equipos de CI son compartidos, y en local seguirían fallando | Descartada |
| Medir el tiempo de procesador de todo el proceso | Sirve también para trabajo en otro hilo | Cuenta tareas ajenas, como compilar código al vuelo: llega a 677 ms con el equipo cargado, demasiado cerca del límite | Descartada |

## 3. Diagramas

Prueba de acordes, antes y después, con el equipo ocupado:

```mermaid
sequenceDiagram
    participant P as Prueba
    participant D as Detector (otro hilo)
    Note over P,D: Antes
    P->>D: seis bloques de golpe
    D--xD: descarta los que esperan más de 45 ms
    P->>P: espera 15 s a un acorde que ya no suena
    P->>P: falla
    Note over P,D: Después
    loop hasta que se reconoce o pasan 15 s
        P->>D: el siguiente bloque del mismo sonido
        D-->>P: acorde reconocido, si pudo analizarlo a tiempo
    end
    P->>P: comprueba que es Do mayor
```

Qué espera cada paso de la prueba de la bóveda:

```mermaid
flowchart LR
    A[Reproducir] -->|suena el clip 1| B[Silenciar la pista]
    B -->|el motor se ha parado y no hay clip nuevo| C[Quitar el silencio]
    C -->|suena el clip 2| D[Dejar la pista sola]
    D -->|suena el clip 3| E[Parar]
    E --> F[Siguen siendo tres clips]
```

## 4. Implementación

- **Qué se cambió y dónde:** solo pruebas. No cambia el código de la app.
  - `test/golden_acoustic/chord_truth_corpus_test.dart`: el primer caso envía un bloque de 1024 muestras cada 22 ms hasta que se reconoce Do mayor. La señal se genera una sola vez y dura 15 s.
  - `test/features/media_vault/us_5_3_media_vault_playback_and_persistence_test.dart`: las esperas fijas pasan a esperar lo que se comprueba. Tras silenciar, espera la segunda parada del motor. Quitar el silencio y dejar la pista sola piden una parada en el acto, ni cero ni dos. La línea de tiempo dura 64 s, para que el bucle no relance el audio durante la prueba.
  - `test/features/universal_importer/us_fs_02_fast_polyphonic_song_transcription_test.dart`: el límite de 800 ms se mide sobre `transcribeAudioToScoreResult` con el reloj del hilo. El resto de la prueba sigue usando `parseScoreData`.
  - `test/core/performance/a2_us_1_7_heavy_compute_isolate_offload_test.dart`: el límite de 16 ms se mide con el reloj del hilo. Además, las muestras leídas tienen que compartir la memoria del archivo.
  - `test/helpers/thread_cpu_time.dart` (nuevo) y su prueba: leen el reloj del hilo en Linux, Android, macOS e iOS de 64 bits. En el resto usan el reloj de pared.
- **Qué fue distinto al plan, y por qué:**
  - Esperar a que suene el clip no bastaba en la bóveda. La reproducción es en bucle y la línea de tiempo duraba 4 s: si quitar el silencio no relanzaba el audio, la espera recogía el de la vuelta siguiente. Por eso se alargó la línea de tiempo y se cuentan las paradas del motor.
  - El límite de 16 ms no detecta que el lector copie el SoundFont muestra a muestra: en este equipo la copia tarda 8,5 ms. Se añadió una comprobación que no depende del reloj, la de compartir la memoria.
- **Constantes nuevas y su justificación:**
  - 60 000 ms: comienzo del segundo clip de la bóveda, de 4 s. La línea de tiempo dura así 64 s, más que los 60 s que suman como mucho las cuatro esperas de esa prueba.
  - 22 ms entre bloques: un bloque de 1024 muestras dura 21,33 ms a 48 kHz y `Timer` cuenta milisegundos enteros. Así la prueba no envía más rápido que el sonido.
  - 15 s de señal: lo que dura el plazo de la espera, que no cambia.
  - 15 s de plazo y 10 ms entre consultas en la bóveda: los mismos valores que la espera de la prueba de acordes. El plazo solo evita que la prueba se cuelgue.
  - 3 y 16: el número del reloj del hilo en Linux y Android, y en macOS e iOS.
  - 300 ms, 100 ms, 200 ms y 5 ms en la prueba de la ayuda: cada archivo explica los márgenes junto a la cifra.
- **Cómo volver atrás si falla:** revertir el commit de este expediente. No cambia datos guardados ni ajustes.

## 5. Pruebas

Con ocho arranques a la vez, limitados a dos núcleos físicos (cuatro hilos), sin tarjeta de sonido. El antes es `qa` (`311b69c2`), con 24 arranques. El después, con 40. La medida de la bóveda se detuvo dos veces por temperatura (36 s en total), y aun así pasó entera; las demás, ninguna.

| Prueba | Antes del cambio | Después del cambio | Dónde está |
|---|---|---|---|
| El acorde de Do mayor se reconoce a 48 kHz | 12 de 24 pasan. Los 12 fallos agotan los 15 s | 40 de 40 | `test/golden_acoustic/chord_truth_corpus_test.dart` |
| La bóveda reproduce, silencia, deja sola y guarda el catálogo | 15 de 24 pasan | 40 de 40 | `test/features/media_vault/us_5_3_media_vault_playback_and_persistence_test.dart` |
| Transcripción de 60 s en menos de 800 ms | 17 de 24 pasan. Los fallos miden de 840 a 990 ms entre los mostrados | 40 de 40 | `test/features/universal_importer/us_fs_02_fast_polyphonic_song_transcription_test.dart` |
| Lectura del SoundFont en menos de 16 ms | 17 de 24 pasan. Los fallos miden de 17 a 29 ms | 40 de 40 | `test/core/performance/a2_us_1_7_heavy_compute_isolate_offload_test.dart` |
| La ayuda cuenta el trabajo del hilo y no la espera (nueva) | No existía | Pasa. Falla si se cambia al reloj de pared | `test/helpers/thread_cpu_time_test.dart` |

Sin carga, los cuatro archivos y la prueba de la ayuda pasan enteros: 17 pruebas, 0 fallos.

Se estropeó a propósito lo que comprueba cada prueba, un error cada vez:

| Error provocado | Resultado | Línea del fallo |
|---|---|---|
| La señal de la prueba es La menor | Falla | `Condition not met within 0:00:15.000000` |
| El reconocedor devuelve menor donde había mayor | Falla | `Condition not met within 0:00:15.000000` |
| Silenciar vuelve a lanzar el audio porque no mira qué pistas se oyen | Falla | `No llegó en 15 s: la segunda parada tras silenciar` |
| Silenciar para el motor y vuelve a lanzar la mezcla guardada | Falla | `Expected: <1>`, `Actual: <2>` |
| Quitar el silencio no relanza el audio | Falla | Paradas del motor: `Expected: <3>`, `Actual: <2>` |
| Quitar el silencio relanza dos veces | Falla | Paradas del motor: `Expected: <3>`, `Actual: <4>` |
| La transcripción pierde el tope de 480 ventanas | Falla | `Expected: a value less than <800>`, `Actual: <974>` |
| El lector del SoundFont copia muestra a muestra | Falla | `Las muestras deben ser una vista de los bytes, no una copia` |
| La ayuda usa el reloj de pared | Falla | `Expected: a value less than <0:00:00.100000>`, `Actual: <0:00:00.301536>` |

- **Comprobado en la app:** no. El cambio solo toca pruebas.
- **Comprobado al oído, si hay sonido:** no aplica.
- **Lo que no se probó:**
  - La CI, y los relojes de macOS, Windows y ARM.
  - El límite de 800 ms en un procesador más rápido. El error provocado mide 974 ms: con uno un 20 % más rápido, pasaría.

## 6. Arreglos

| Fecha | Fallo | Causa | Arreglo | Prueba que evita que vuelva |
|---|---|---|---|---|
| 2026-12-28 | La prueba nueva de la bóveda pasaba aunque quitar el silencio no relanzara el audio | La espera recogía el audio de la vuelta siguiente del bucle | Línea de tiempo de 64 s y cuenta exacta de paradas del motor | La misma prueba, con ese error provocado |
| 2026-12-28 | La prueba del SoundFont pasaba aunque el lector copiara las muestras | Copiar 1 MB tarda menos que el límite de 16 ms | Se comprueba que comparten la memoria del archivo | La misma prueba, con ese error provocado |

## 7. Cierre

- [x] Se cumplen todos los puntos de «Hecho cuando».
- [ ] CI está en verde.
- [x] Una persona lo usó en la app. No aplica: no cambia la app.
- [x] Los textos nuevos están en español e inglés. No aplica: no hay textos de interfaz nuevos.
- [x] No queda ninguna pieza terminada sin conectar.
- [x] Los documentos relacionados están actualizados. No aplica: no cambia el comportamiento de la app.
