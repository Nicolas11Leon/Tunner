# Expediente 1531: usar el registrador inyectado en la entrada y la salida de audio

## Metadatos del Expediente

- **Issue:** [#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531)
- **Épica, fase y carril:** [TP23-E06 (#1506)](https://github.com/Nicolas11Leon/Tunner/issues/1506) · EST Fase 0 · Carril plataforma
- **Tipo:** Fallo
- **Estado:** Pruebas
- **PR:** [#1636](https://github.com/Nicolas11Leon/Tunner/pull/1636)
- **ADR y casos de uso relacionados:** [ADR 0292](../../04_adrs/0292_explicit_logger_composition_roots.md) (cada composición lleva su registrador) y [UC 259](../../02_use_cases/259_uc_no_service_locator_singletons_fallbacks.md). No hay ADR nuevo: el cambio vuelve a cumplir el ADR 0292.

---

## 1. Plan

- **Qué problema tiene el usuario:** quien diagnostica un fallo de sonido no ve en el registro de su sesión los avisos del micrófono ni de la salida. Se van a un registrador global, compartido por todas las composiciones, y la comprobación de arquitectura ARCH-07 falla en `qa`.
- **Qué cambiará:** todo componente de audio que crea la composición de la app usará el registrador que esta recibe. Dos composiciones en el mismo proceso no mezclarán sus avisos.
- **Qué no se va a tocar:** el texto y el nivel de los avisos, los motores de audio, la composición sin interfaz (`headless_composition_root.dart`) y los servicios de otras capas que nombran el registrador global por su cuenta.
- **Hecho cuando:**
  - `lib/app` no nombra ningún registrador global y ARCH-07 pasa sin exclusiones nuevas;
  - un fallo de entrada (permiso de micrófono denegado) y uno de salida (sonido que no se puede decodificar) llegan al registrador de su composición, y solo a él;
  - las pruebas de composición y de arquitectura pasan.

## 2. Análisis

### Estado actual y causa

El commit `b49e1a0f` ([PR #1267](https://github.com/Nicolas11Leon/Tunner/pull/1267), 20 de diciembre de 2026) quiso que los motores de audio dejaran constancia de sus errores y les pasó `StudioDebugLogger.instance`, en `lib/app/studio_composition_root.dart:207` y `:214`. La misma función ya tenía el registrador recibido, `effectiveLogger`, y lo usaba para el resto. El ADR 0292, de nueve días antes, pide que todos los servicios usen esa misma referencia.

Al revisar los demás componentes de audio de esa función aparecen tres que aceptan un registrador y no lo reciben:

| Componente | Línea | Qué pasa hoy con sus avisos |
|---|---|---|
| `NativeStudioAudioEngine` (salida) | 207 | Van al registrador global |
| `StudioAudioInputEngine` (entrada) | 214 | Van al registrador global |
| `FfmpegAudioTranscoderService` | 206, 228, 291 | Van a otro registrador global, el de la salida de errores, que es su valor por defecto |
| `StudioAudioDeviceMatrixService` | 215 | Se pierden: su valor por defecto no escribe nada |
| `NativeDspFfiBridge` | 171 | Se pierden, por el mismo motivo |

ARCH-07 solo busca el nombre del registrador global en `lib/app`, así que detecta los dos primeros y no los otros tres.

- **Piezas ya escritas que se pueden aprovechar:** los cinco componentes ya aceptan `logger` en su constructor. No hay que tocar ninguno.
- **Drivers:** `qa` en verde para poder protegerla (EST-005) y cumplir el ADR 0292.
- **Killers:**
  - *Avisos nuevos que ensucien la consola.* Señal: una prueba que exige silencio falla. Respuesta: los avisos que se perdían son errores reales; no se rebaja ninguno.
  - *Que una prueba dependa del registrador global.* Señal: falla al inyectar otro. Respuesta: se busca antes de cambiar.

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| Pasar `effectiveLogger` a los cinco componentes | Cumple el ADR 0292 entero; todo en un archivo | Nada | Elegida |
| Pasarlo solo a los dos que detecta ARCH-07 | Dos líneas | Los avisos del transcodificador, la matriz y el puente siguen fuera | Descartada: el issue pide propagarlo a los componentes de audio |
| Cambiar el valor por defecto de los constructores | Ningún componente podría olvidarlo | Toca otras capas y muchas pruebas | Descartada: el issue limita el cambio a la composición |
| Excluir el archivo de ARCH-07 | Verde inmediato | Anula la comprobación; el issue lo prohíbe | Descartada |

## 3. Diagramas

```mermaid
flowchart LR
    subgraph Antes
        A1[Registrador de la sesión] --> A2[Archivos, proyecto, persistencia]
        A3[Registrador global] --> A4[Entrada y salida de audio]
        A5[Registrador global de errores] --> A6[Transcodificador]
        A7[Ninguno] --> A8[Matriz de dispositivos y puente DSP]
    end
    subgraph Después
        B1[Registrador de la sesión] --> B2[Archivos, proyecto, persistencia]
        B1 --> B4[Entrada y salida de audio]
        B1 --> B6[Transcodificador]
        B1 --> B8[Matriz de dispositivos y puente DSP]
    end
```

```mermaid
sequenceDiagram
    participant A as Composición A
    participant B as Composición B
    participant RA as Registrador de A
    participant RB as Registrador de B
    A->>A: el micrófono está denegado
    A->>RA: aviso de StudioAudioInputEngine
    A->>A: el sonido no se puede decodificar
    A->>RA: aviso de NativeStudioAudioChannel
    Note over B,RB: B no recibe nada
```

## 4. Implementación

- **Qué se cambió y dónde:**
  - `lib/app/studio_composition_root.dart`: los cinco componentes de audio de la tabla reciben `effectiveLogger`. El transcodificador se crea una sola vez y se reparte a los tres sitios que lo usan, en vez de crear tres.
  - `test/app/audio_logger_injection_test.dart` (nuevo): dos composiciones a la vez, cada una con su registrador de prueba. Provoca un micrófono denegado en la primera y un sonido que no se puede decodificar en la segunda.
  - `test/core/architecture/a2_us_8_2_no_service_locator_or_fallbacks_test.dart`: ARCH-07 gana una segunda comprobación. Lee qué servicios de audio aceptan un registrador y falla si la composición crea alguno sin pasárselo. La comprobación que ya existía no cambia.
- **Qué fue distinto al plan, y por qué:** la segunda comprobación de ARCH-07 no estaba prevista. Se añadió porque la primera no ve a los tres componentes que se olvidan del registrador: solo busca el nombre del global.
- **Constantes nuevas y su justificación:** no hay.
- **Cómo volver atrás si falla:** revertir el commit `3bf06290`. No cambia datos guardados ni ajustes.

## 5. Pruebas

| Prueba | Antes del cambio | Después del cambio | Dónde está |
|---|---|---|---|
| La composición no nombra el registrador global (ARCH-07) | Falla en `studio_composition_root.dart` | Pasa | `test/core/architecture/a2_us_8_2_no_service_locator_or_fallbacks_test.dart` |
| La composición da su registrador a cada servicio de audio (ARCH-07, nueva) | Falla | Pasa | El mismo archivo |
| Entrada: el micrófono denegado se anota solo en su composición | Falla: el registrador de prueba no recibe nada | Pasa: un aviso, y el otro registrador y el global quedan vacíos | `test/app/audio_logger_injection_test.dart` |
| Salida: el sonido que no se puede decodificar se anota solo en su composición | Falla: el registrador de prueba no recibe nada | Pasa: avisan el canal y el transcodificador, y el otro registrador y el global quedan vacíos | El mismo archivo |

Se comprobó que las pruebas detectan cada olvido, provocándolo a propósito:

| Error provocado | Lo detectan |
|---|---|
| El motor de salida vuelve al registrador global | ARCH-07 y la prueba de salida |
| El motor de entrada vuelve al registrador global | ARCH-07 y la prueba de entrada |
| El transcodificador no recibe registrador | La comprobación nueva de ARCH-07 y la prueba de salida |
| La matriz de dispositivos no recibe registrador | La comprobación nueva de ARCH-07 |
| El puente DSP no recibe registrador | La comprobación nueva de ARCH-07 |

Puerta de calidad completa en local, sin tarjeta de sonido:

| Comprobación | Resultado |
|---|---|
| Análisis, formato, tamaño de archivos y guiones de CI | Sin avisos |
| Cobertura | 89,01 % (mínimo 70 %) |
| Grupo 0, el de arquitectura y composición | 2256 pasan, 0 fallan |
| Grupo 1 | 898 pasan, 2 fallan: las de iconos ([#1530](https://github.com/Nicolas11Leon/Tunner/issues/1530)), que ya fallan en `qa` |
| Grupo 2 | 871 pasan, 0 fallan |
| Grupo 3 | 918 pasan, 0 fallan. Incluye la mezcla de dos platos ([#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523)), que falla al azar |

En la CI del [PR #1636](https://github.com/Nicolas11Leon/Tunner/pull/1636), el grupo de arquitectura y composición, `Test Shard (0/4)`, pasa: [2257 pruebas, 0 fallos](https://github.com/Nicolas11Leon/Tunner/actions/runs/52205555339/job/161438448832).

Con los arreglos de los PR [#1634](https://github.com/Nicolas11Leon/Tunner/pull/1634), [#1635](https://github.com/Nicolas11Leon/Tunner/pull/1635), [#1636](https://github.com/Nicolas11Leon/Tunner/pull/1636) y [#1637](https://github.com/Nicolas11Leon/Tunner/pull/1637) juntos, la puerta completa pasa en local: los cuatro grupos suman 4957 pruebas sin fallos, la cobertura es del 89,00 % y pasan los cuatro archivos de integración.

- **Comprobado en la app:** no. El cambio solo decide a qué registrador llega cada aviso.
- **Comprobado al oído, si hay sonido:** no aplica.
- **Lo que no se probó:** un micrófono o una salida reales que fallen. La denegación del permiso la responde el sustituto del sistema que usa la prueba.

### Lo que queda fuera

El issue limita el cambio a la composición. Siguen nombrando el registrador global por su cuenta:

- `audio_synthesizer_service.dart` (9 avisos), `pitch_detector_service.dart` (7) y `practice_recorder_service.dart` (2), que no aceptan un registrador;
- `StudioAudioEngine`, la salida de reserva cuando no hay motor nativo, que tampoco lo acepta;
- el puente DSP de la composición sin interfaz (`headless_composition_root.dart:161`), que lo acepta y no lo recibe.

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
- [x] Los documentos relacionados están actualizados. No aplica: el ADR 0292 ya describe este comportamiento.
