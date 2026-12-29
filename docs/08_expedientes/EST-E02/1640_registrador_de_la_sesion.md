# Expediente 1640: que todos los servicios anoten sus avisos en el registro de su sesión

## Metadatos del Expediente

- **Issue:** [#1640](https://github.com/Nicolas11Leon/Tunner/issues/1640) (EST-090)
- **Épica, fase y carril:** [EST-E02 (#1537)](https://github.com/Nicolas11Leon/Tunner/issues/1537) · EST Fase 0 · Carril Plataforma
- **Tipo:** Fallo
- **Estado:** Pruebas
- **PR:** [#1644](https://github.com/Nicolas11Leon/Tunner/pull/1644). Amplía la prueba y la comprobación de arquitectura del [PR #1636](https://github.com/Nicolas11Leon/Tunner/pull/1636), que ya está en `qa`
- **ADR y casos de uso relacionados:** [ADR 0292](../../04_adrs/0292_explicit_logger_composition_roots.md) (cada composición lleva su registrador) y [UC 259](../../02_use_cases/259_uc_no_service_locator_singletons_fallbacks.md). No hay ADR nuevo: el cambio termina de cumplir el ADR 0292.

---

## 1. Plan

- **Qué problema tiene el usuario:** quien busca la causa de un fallo no encuentra en el registro de su sesión los avisos del sintetizador, el afinador, la grabadora, los ajustes, los archivos ni la importación. Unos van a un registrador global, que comparten todas las sesiones, y otros se pierden.
- **Qué cambiará:** todo servicio que cree la app o el servidor MCP escribirá en el registrador de su sesión. También los avisos que nacen en el segundo hilo del afinador.
- **Qué no se va a tocar:** el texto y el nivel de los avisos, los servicios que hoy no avisan de nada (son otros issues del hallazgo H-16), las vistas que crean su propio modelo cuando nadie se lo da y los motores de reserva que `DjDeckAudioService` y `AudioPlaybackService` crean cuando nadie les da uno, porque la app siempre se lo da.
- **Hecho cuando:**
  - en `lib/`, `StudioDebugLogger.instance` solo aparece en su propio archivo y en `main.dart`;
  - ARCH-07 lo exige en todo `lib/`, sin lista de excepciones, y falla si una composición crea un servicio sin darle su registrador;
  - con dos sesiones abiertas a la vez, cada aviso llega solo a la suya.

## 2. Análisis

### Estado actual y causa

El ADR 0292 pide que todos los servicios usen el registrador que recibe su composición. El [#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531) lo corrige en la entrada y la salida de audio. Estos son los que faltan:

| Servicio | Quién lo crea | Qué pasa hoy con sus avisos |
|---|---|---|
| `AudioSynthesizerService` | `studio_composition_root.dart:230` | 9 avisos al registrador global; no acepta otro |
| `PitchDetectorService` | `:355` | 7 avisos al global; no acepta otro. Los de su segundo hilo se pierden |
| `PracticeRecorderService` | `:367` | 2 avisos al global; no acepta otro |
| `JsonLocalPersistenceService` | `:371` y `:405` | Al global: acepta uno y no lo recibe |
| `DjKeymapPersistenceService` | `:419` | Al global, por lo mismo |
| `DjConsoleBlueprintStorageService` | `:423` | Al global, por lo mismo |
| `DjMidiProfilePersistenceService` | Nadie en `lib/` | Iría al global |
| `UniversalMediaIoService` (bóveda) | `:446`, y el módulo de la bóveda del servidor MCP | A otro global, el de la salida de errores |
| `LocalDiskStudioFileSystemRepository` | `:242` | Se pierden |
| `UniversalScoreImporterService` | `:374` | Se pierden |
| `StudioAudioEngine` (salida de reserva) | `:212` | Se pierden: no acepta registrador y sus canales tampoco lo reciben |
| `PracticeRecorderController` | `tuner_vm_context.dart:408` | Se pierden |
| `NativeDspFfiBridge` (servidor MCP) | `headless_composition_root.dart:161` | Se pierden |

Las líneas son de `qa` en `311b69c2`, que ya incluye el #1531.

El segundo hilo del afinador es un caso aparte. Dos hilos de Dart no comparten objetos: al pasarle el registrador recibiría una copia, y lo que anotara en ella no llegaría a la sesión.

Hay un límite que condiciona el cambio: ningún archivo modificado puede pasar de 700 líneas ([ADR 0291](../../04_adrs/0291_arch21_loc_limit_changed_sources_ci.md)). `audio_synthesizer_service.dart` tiene 753 y `pitch_detector_service.dart`, 697.

- **Piezas ya escritas que se pueden aprovechar:**
  - la mayoría de servicios de `lib/` ya aceptan `IStudioLogger logger = const NoOpStudioLogger()`; se sigue esa forma;
  - la prueba de dos composiciones a la vez y la lectura de constructores de ARCH-07, del PR #1636;
  - el canal de mensajes que ya une los dos hilos del afinador.
- **Drivers:** cumplir el ADR 0292 entero y que el registro de una sesión sirva para diagnosticar.
- **Killers:**
  - *Que un servicio nuevo se olvide del registrador y sus avisos se pierdan en silencio.* Señal: ninguna, por eso es peligroso. Respuesta: ARCH-07 falla si una composición crea sin registrador cualquier clase que lo acepte.
  - *Que alguna prueba cuente con el registrador global.* Señal: falla al cambiar el valor por defecto. Respuesta: se busca antes de cambiar; solo una lo nombra, y prueba el propio registrador.
  - *Que los avisos del segundo hilo lleguen con la sesión ya cerrada.* Señal: un aviso después de parar. Respuesta: viajan por el mismo canal que las lecturas, que ya se ignora al parar.

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| Mudo por defecto, lo da la composición y ARCH-07 vigila los olvidos | La misma forma que el resto de `lib/`; las pruebas no cambian | Un olvido no se ve al compilar, solo en ARCH-07 | Elegida |
| Registrador obligatorio en cada constructor | El compilador detecta el olvido | Cambian decenas de archivos de prueba para la misma garantía | Descartada |
| Registrador del entorno (`Zone`) | No hay que pasarlo | Vuelve a ser una dependencia oculta, justo lo que quitó el ADR 0292 | Descartada |
| Dejar el global por defecto y pasar el bueno en las composiciones | Menos cambios | Quien se olvide mezcla sesiones, y el issue lo prohíbe | Descartada |

Para el segundo hilo del afinador:

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| Mandar cada aviso como mensaje al hilo principal | Llega a la sesión, sea cual sea el registrador | El error viaja como texto | Elegida |
| Pasar una copia del registrador | Una línea | Solo sirve para el que escribe en consola; uno que guarde los avisos no los vería | Descartada |
| Dejarlo mudo | Nada que hacer | Se siguen perdiendo los avisos de la biblioteca nativa | Descartada |

## 3. Diagramas

```mermaid
flowchart LR
    subgraph Antes
        A1[Sesión] --> A2[Entrada y salida de audio]
        A3[Global] --> A4[Sintetizador, afinador, grabadora, ajustes, consola DJ]
        A5[Global de errores] --> A6[Bóveda]
        A7[Ninguno] --> A8[Archivos, importador, salida de reserva, puente MCP, segundo hilo del afinador]
    end
    subgraph Después
        B1[Sesión] --> B2[Todos los servicios]
    end
```

Aviso del segundo hilo del afinador:

```mermaid
sequenceDiagram
    participant W as Segundo hilo del afinador
    participant P as Afinador (hilo principal)
    participant R as Registrador de la sesión
    W->>P: mensaje con etiqueta, texto, error y traza
    alt sigue escuchando
        P->>R: aviso
    else ya se paró o se reinició
        P->>P: se ignora, como las lecturas viejas
    end
```

## 4. Implementación

- **Qué se cambió y dónde:**
  - `AudioSynthesizerService`, `PitchDetectorService`, `PracticeRecorderService` y `StudioAudioEngine` aceptan el registrador de la sesión y lo pasan a los motores y canales que crean.
  - En el sintetizador, un método privado sustituye a los nueve avisos repetidos y una función local crea los cuatro canales. Cada canal sigue siendo propio o del motor con la misma condición. El archivo pasa de 753 a 700 líneas.
  - En el afinador, un método privado sustituye a seis avisos de nivel `warning`. El aviso de nivel `error` no cambia. El archivo pasa de 697 a 691 líneas.
  - `lib/features/tuner/data/dsp_worker_logger.dart` (nuevo): el segundo hilo del afinador manda cada aviso como mensaje. El hilo principal lo escribe después de la comprobación de generación que ya hacían las lecturas.
  - Los cuatro servicios de ajustes y consola DJ que usaban el registrador global por defecto usan ahora el mudo.
  - `studio_composition_root.dart` da su registrador a todos los servicios de la tabla del análisis, y `headless_composition_root.dart` al puente DSP.
  - `tuner_vm_context.dart` se lo da al controlador de la grabadora.
  - La bóveda del servidor MCP crea su servicio de archivos con el registrador de la fachada.
  - ARCH-07 mira ahora todo `lib/` y las dos composiciones.
- **Qué fue distinto al plan, y por qué:**
  - La rama ya no parte de la del PR #1636: parte de `qa`, que lo incluye.
  - Para que el sintetizador quedara en 700 líneas no bastó con los dos cambios previstos. La función de los canales decide además si cada canal es propio.
  - El importador de la bóveda también necesitaba el registrador: el servicio de archivos crea uno mudo si no se lo dan.
  - ARCH-07 descarta las llamadas a métodos estáticos: solo cuenta como construcción el nombre de la clase o el de un constructor con nombre.
- **Constantes nuevas y su justificación:** no hay.
- **Cómo volver atrás si falla:** revertir el commit del cambio. No cambia datos guardados ni ajustes.

## 5. Pruebas

| Prueba | Antes del cambio | Después del cambio | Dónde está |
|---|---|---|---|
| Solo `main.dart` lee el registrador global (ARCH-07) | Falla: nombra siete servicios | Pasa | `test/core/architecture/a2_us_8_2_no_service_locator_or_fallbacks_test.dart` |
| Las dos composiciones dan su registrador a cada servicio (ARCH-07) | Falla: nombra seis servicios de la app | Pasa | `test/core/architecture/a2_us_8_2_no_service_locator_or_fallbacks_test.dart` |
| Sintetizador y afinador, con dos sesiones | Falla: el registrador de prueba no recibe nada | Pasa | `test/app/session_logger_injection_test.dart` |
| Grabadora, ajustes, controlador de la grabadora e importador | Falla en el primer aviso, por lo mismo | Pasa | `test/app/session_logger_injection_test.dart` |
| Bóveda | Falla | Pasa | `test/app/session_logger_injection_test.dart` |
| Consola DJ: mapa de teclas y consolas guardadas | Falla | Pasa | `test/app/session_logger_injection_test.dart` |
| Consola DJ: ajustes | Falla | Pasa | `test/app/session_logger_injection_test.dart` |
| Archivos del espacio de trabajo | Falla | Pasa | `test/app/session_logger_injection_test.dart` |
| Salida de reserva | Falla | Pasa | `test/app/session_logger_injection_test.dart` |
| Puente DSP sin interfaz y bóveda del servidor MCP | Falla | Pasa | `test/app/session_logger_injection_test.dart` |
| Cada afinador anota los avisos de su segundo hilo | No compila: el afinador no acepta registrador | Pasa | `test/features/tuner/pitch_worker_logger_test.dart` |
| Un aviso que llega después de parar se ignora | No compila, por lo mismo | Pasa | `test/features/tuner/pitch_worker_logger_test.dart` |

«Antes del cambio» es `qa` en `311b69c2`, con las pruebas nuevas copiadas encima. Las cifras de cada archivo son:

| Archivo de pruebas | Antes del cambio | Después del cambio |
|---|---|---|
| ARCH-07 y el resto de su archivo | 5 pasan, 2 fallan | 7 pasan |
| Pruebas de dos sesiones | 0 pasan, 8 fallan | Sus 8 pasan |
| Pruebas del segundo hilo | No compila | Sus 2 pasan |

Cada prueba de dos sesiones provoca los fallos solo en la primera. Comprueba que esos avisos no llegan a la segunda y que el global no escribe nada.

Las dos pruebas nuevas pasaron 40 de 40 veces cada una con ocho arranques a la vez, limitados a dos núcleos físicos.

Se provocaron a propósito 19 errores, uno cada vez, y las pruebas detectaron los 19:

| Error provocado | Lo detectan |
|---|---|
| La composición no da registrador al sintetizador | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador al afinador | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador a la grabadora | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador a los ajustes del afinador | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador a los ajustes de la consola DJ | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador al mapa de teclas | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador a las consolas guardadas | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador a los archivos del espacio de trabajo | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador al importador | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador a la salida de reserva | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador a la bóveda | ARCH-07 y la prueba de dos sesiones |
| La composición no da registrador al puente DSP sin interfaz | ARCH-07 y la prueba de dos sesiones |
| El importador de la bóveda no lo recibe | La prueba de dos sesiones. ARCH-07 no lo ve, porque el importador se crea dentro de los argumentos de la bóveda |
| El controlador de la grabadora no lo recibe | La prueba de dos sesiones. ARCH-07 no mira `tuner_vm_context.dart` |
| La bóveda del servidor MCP no usa el registrador de la fachada | La prueba de dos sesiones. ARCH-07 no mira el servidor MCP |
| Los ajustes vuelven al registrador global por defecto | ARCH-07 |
| Un archivo de `lib/features` lee el registrador global | ARCH-07 |
| El segundo hilo no manda sus avisos | La prueba del segundo hilo |
| El aviso se escribe aunque la sesión ya haya parado | La prueba del aviso tardío |

Intentos fallidos al escribir las pruebas:

- El canal roto de la prueba fallaba al crear la composición: la matriz de dispositivos ajusta el volumen y el reproductor escucha su estado. El sustituto responde ahora a esas dos llamadas.
- La consola DJ lee sus ajustes sin que nadie pueda esperar esa lectura. La prueba espera a que llegue el aviso.
- Las dos sesiones usaban el mismo micrófono roto y la segunda recibía su propio aviso. Ahora solo lo usa la primera.
- La grabadora no compilaba: faltaba el campo del registrador.

También se ejecutaron las carpetas que usan estos servicios, además del formato y de `flutter analyze --fatal-infos`, que no dan avisos:

| Carpetas de `test/` | Resultado |
|---|---|
| `app` y `core/architecture` | 72 pasan |
| `features/audio_synthesizer`, `features/tuner`, `features/practice_recorder` y `features/persistence` | 674 pasan |
| `features/dj_console`, `features/media_vault`, `features/architecture`, `core/audio` y `mcp` | 863 pasan y 1 falla |

La que falla es la prueba de reproducción de la bóveda, que depende de la carga del equipo ([#1639](https://github.com/Nicolas11Leon/Tunner/issues/1639), corregida en el [PR #1643](https://github.com/Nicolas11Leon/Tunner/pull/1643)). Ejecutada sola en esta rama, pasa.

- **Comprobado en la app:** no. El cambio solo decide a qué registrador llega cada aviso.
- **Comprobado al oído, si hay sonido:** no aplica.
- **Lo que no se probó:**
  - Un micrófono, una salida o un disco reales que fallen. Las pruebas usan sustitutos y archivos dañados.
  - Los avisos de `DjMidiProfilePersistenceService`: nada lo crea en `lib/`. ARCH-07 impide que vuelva a usar el global.
  - La salida de reserva y el canal de audio se probaron con uno de sus avisos, el del canal sin el complemento de audio.

## 6. Arreglos

| Fecha | Fallo | Causa | Arreglo | Prueba que evita que vuelva |
|---|---|---|---|---|
| 2026-12-28 | La grabadora no compilaba con el cambio a medias | Faltaba el campo del registrador | Se añadió el campo | Cualquier prueba que compile la grabadora |
| 2026-12-28 | Las pruebas de dos sesiones podían fallar con el equipo cargado | La espera del aviso era de 2 s | Sube a 10 s; termina antes si el aviso llega (auditoría) | `test/app/session_logger_injection_test.dart` |
| 2026-12-28 | Otra causa posible de fallo con el equipo cargado | La segunda sesión anota ocho avisos propios al arrancar, y podían llegar tarde | Se comprueba que no reciba los avisos de la primera, no que esté vacía (auditoría) | `test/app/session_logger_injection_test.dart` |
| 2026-12-28 | El análisis daba siete avisos en la prueba | Usaba `vmCtx`, que es de uso interno del modelo de vista, y una importación sobraba | Provoca los fallos con las acciones públicas del modelo de vista. Queda una excepción anotada: leer una toma no tiene acción propia (auditoría) | `flutter analyze --fatal-infos` |

## 7. Cierre

- [x] Se cumplen todos los puntos de «Hecho cuando».
- [ ] CI está en verde.
- [ ] Una persona lo usó en la app.
- [x] Los textos nuevos están en español e inglés. No aplica: no hay textos de interfaz nuevos.
- [x] No queda ninguna pieza terminada sin conectar.
- [x] Los documentos relacionados están actualizados. No aplica: el ADR 0292 ya describe este comportamiento.
