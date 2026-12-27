# Expediente 1531: usar el registrador inyectado en la entrada y la salida de audio

## Metadatos del Expediente

- **Issue:** [#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531)
- **Épica, fase y carril:** [TP23-E06 (#1506)](https://github.com/Nicolas11Leon/Tunner/issues/1506) · EST Fase 0 · Carril plataforma
- **Tipo:** Fallo
- **Estado:** Análisis
- **PR:** pendiente de abrir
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
