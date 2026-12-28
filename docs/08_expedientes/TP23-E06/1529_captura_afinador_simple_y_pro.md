# Expediente 1529: comprobar la captura del afinador en los modos Simple y Pro

## Metadatos del Expediente

- **Issue:** [#1529](https://github.com/Nicolas11Leon/Tunner/issues/1529)
- **Épica, fase y carril:** [TP23-E06 (#1506)](https://github.com/Nicolas11Leon/Tunner/issues/1506) · EST Fase 0 · Carril plataforma
- **Tipo:** Fallo
- **Estado:** Pruebas
- **PR:** [#1637](https://github.com/Nicolas11Leon/Tunner/pull/1637)
- **ADR y casos de uso relacionados:** [ADR 0363](../../04_adrs/0363_universal_simple_pro_progressive_disclosure.md) (la app arranca en Simple), [UC 22](../../02_use_cases/22_uc_dual_experience_mode.md), [UC 100](../../02_use_cases/100_uc_universal_simple_pro_and_zero_silent_failures.md) y la [especificación QA-03](../../03_technical_specifications/qa_03_linux_studio_integration.md). No hay ADR nuevo: cambia una prueba, no la app.

---

## 1. Plan

- **Qué problema tiene el usuario:** nadie comprueba que el afinador escuche y muestre la nota en el modo con el que arranca la app. La única prueba completa del afinador busca un botón que solo existe en modo Pro, falla siempre y deja en rojo la integración de `qa`.
- **Qué cambiará:** habrá dos pruebas de integración del afinador. Una usa el modo inicial, Simple, sin tocar nada. La otra pasa a Pro con el botón que pulsaría una persona. Cada una activa la escucha, recibe un La4 conocido, comprueba la nota en pantalla y para.
- **Qué no se va a tocar:** la app, el modo inicial y las pruebas de DJ y de partituras del mismo archivo.
- **Hecho cuando:**
  - la prueba del modo inicial no cambia de modo y la de Pro llega a él desde la interfaz;
  - las dos comprueban el inicio, la nota y la parada, y fallan si el botón no llega al motor de captura;
  - los cuatro archivos de integración de Linux pasan en CI.

## 2. Análisis

### Estado actual y causa

La prueba (`integration_test/studio_workflows_integration_test.dart:110`) busca `pro_persistent_mic_toggle_btn` nada más abrir el afinador. Se escribió el 11 de diciembre de 2026, cuando la app arrancaba en Pro. El [PR #1499](https://github.com/Nicolas11Leon/Tunner/pull/1499) (commit `ab806cc4`, 20 de diciembre) puso Simple como modo inicial, según el ADR 0363, y adaptó 17 pruebas de widgets. La de integración quedó sin adaptar.

| Trabajo `Run Integration Tests (Linux Xvfb)` | Pasa | Falla |
|---|---|---|
| Ejecuciones terminadas antes del PR #1499 | 27 | 0 |
| La del propio [PR #1499](https://github.com/Nicolas11Leon/Tunner/actions/runs/50717457235) y las terminadas después | 0 | 4 |

El fallo es siempre el mismo: `Found 0 widgets with key 'pro_persistent_mic_toggle_btn'`. Es de la prueba, no del micrófono: se detiene antes de pulsar nada.

### Qué muestra cada modo

| | Simple (inicial) | Pro |
|---|---|---|
| Botón de escucha | `essential_mic_toggle_btn` | `pro_persistent_mic_toggle_btn` |
| Nota | `essential_note_display` | `melodyne_blob_live_readout_badge` |
| Cómo se llega | Al abrir la app | Botón `toggle_pro_mode_btn` de la barra superior |

- **Piezas ya escritas que se pueden aprovechar:** el micrófono de prueba del mismo archivo (`_ManualPcmInput`) entrega un La4 de 440 Hz al detector real. Solo le falta contar cuántas veces lo arrancan y lo paran.
- **Drivers:** `qa` en verde para poder protegerla (EST-005) y cubrir el modo que ve quien abre la app por primera vez.
- **Killers:**
  - *Una prueba que pasa sin escuchar nada.* Señal: sigue en verde al desconectar el botón. Respuesta: se comprueba desconectándolo a propósito en cada modo.
  - *Confundir la prueba con el micrófono físico.* Respuesta: la entrada es una onda calculada. El micrófono real queda fuera y se dice.

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| Una prueba por modo, con los mismos pasos | Cubre el modo inicial y el Pro; si uno se rompe, se sabe cuál | Unos segundos más de CI | Elegida |
| Buscar cualquiera de los dos botones | Una línea | No se sabe qué modo se probó; el issue lo descarta | Descartada |
| Arrancar la prueba en Pro desde los ajustes | Una línea | Deja sin cubrir el modo inicial y no prueba el cambio de modo | Descartada |
| Volver a Pro como modo inicial | Ninguna prueba cambia | Deshace la decisión del ADR 0363 | Descartada |

## 3. Diagramas

```mermaid
sequenceDiagram
    participant P as Prueba
    participant U as Pantalla del afinador
    participant D as Detector de altura real
    participant M as Micrófono de prueba
    alt Modo inicial
        P->>U: comprueba que está en Simple
    else Modo Pro
        P->>U: pulsa el botón que cambia a Pro
    end
    P->>U: pulsa el botón de escucha de ese modo
    U->>D: empieza a grabar
    D->>M: arranca la captura
    P->>M: entrega un La4 de 440 Hz
    M->>D: muestras de sonido
    D->>U: 440,0 Hz
    P->>U: lee La4 y 440,0 Hz en pantalla
    P->>U: pulsa otra vez el botón
    U->>D: deja de grabar
    D->>M: para la captura
    P->>U: comprueba que la lectura desaparece
```

## 4. Implementación

- **Qué se cambió y dónde:**
  - `integration_test/studio_workflows_integration_test.dart`: la prueba del afinador se divide en dos, una por modo, con los mismos pasos en una función común. El micrófono de prueba anota cada orden de arrancar y de parar que recibe, y la nota suena hasta que aparece en pantalla.
  - `docs/03_technical_specifications/qa_03_linux_studio_integration.md`: el requisito REQ-02 pide un escenario por modo y aclara que la entrada es una onda calculada.
- **Qué fue distinto al plan, y por qué:**
  - En Pro hay dos botones de escucha: el de la barra superior y el del espacio de práctica, que usa la misma clave que el de Simple. Buscar «cualquiera de los dos» habría pulsado un botón distinto en cada modo sin que se notara. La prueba de Pro usa el de la barra.
  - Simple muestra la desviación con dos decimales y Pro con uno. La prueba de Simple comprueba la nota, la frecuencia y el estado «AFINADO», sin fijar los decimales.
  - El detector descarta los bloques de sonido que esperan más de 45 ms. Con una sola entrega, la nota podría perderse en un equipo cargado, así que la prueba la repite hasta que se lee. Es una precaución: medidas sobre el detector con ocho arranques en frío a la vez, las dos formas pasaron 14 de 14 veces. Con la nota repetida, dos de esas veces se descartó un bloque y la lectura llegó igual.
- **Constantes nuevas y su justificación:** cada entrega de sonido tiene 2048 muestras, unos 46 ms a 44,1 kHz, y se repite en cada espera de 25 ms de la prueba. La lectura llega así mucho antes del plazo de cinco segundos, que ya estaba.
- **Cómo volver atrás si falla:** revertir los commits `5498fed9` y `74ea5da8`. No cambian la app.

## 5. Pruebas

| Prueba | Antes del cambio | Después del cambio | Dónde está |
|---|---|---|---|
| El afinador escucha, muestra La4 y para en el modo inicial | No existía | Pasa | `integration_test/studio_workflows_integration_test.dart` |
| El afinador escucha, muestra La4 y para en Pro | Falla siempre: busca el botón de Pro en Simple. Reproducido en local | Pasa | El mismo archivo |

Se comprobó que las pruebas detectan cada error, provocándolo a propósito en la app:

| Error provocado | Modo inicial | Pro |
|---|---|---|
| El botón de escucha de Simple no hace nada | Falla: no se inicia la captura | Pasa |
| El botón de escucha de Pro no hace nada | Pasa | Falla: no se inicia la captura |
| El detector no arranca el motor de captura | Falla: la orden no llega al motor | Falla: la orden no llega al motor |
| El detector no para el motor de captura | Falla: el motor no se para | Falla: el motor no se para |
| El botón de modo no cambia a Pro | Pasa | Falla: sigue en Simple |
| La app arranca en Pro | Falla: el modo inicial no es Simple | Falla: no encuentra el botón que cambia a Pro |

Los cuatro archivos de integración de Linux, con las órdenes de CI:

| Archivo | En local | En la CI del [PR #1637](https://github.com/Nicolas11Leon/Tunner/pull/1637), [trabajo completo](https://github.com/Nicolas11Leon/Tunner/actions/runs/52206025963/job/161440112669) |
|---|---|---|
| `app_boot_integration_test.dart` | 1 pasa | 1 pasa |
| `mcp_dispatcher_roundtrip_integration_test.dart` | 1 pasa | 1 pasa |
| `musicxml_midi_roundtrip_integration_test.dart` | 1 pasa | 1 pasa |
| `studio_workflows_integration_test.dart` | 4 pasan: platos de DJ, afinador en el modo inicial, afinador en Pro y partituras | Las mismas 4 pasan |

Esa ejecución de CI es del commit `c37ab2d6`, anterior a la nota repetida. El resultado de la versión final está en el PR.

Con los arreglos de los PR [#1634](https://github.com/Nicolas11Leon/Tunner/pull/1634), [#1635](https://github.com/Nicolas11Leon/Tunner/pull/1635), [#1636](https://github.com/Nicolas11Leon/Tunner/pull/1636) y [#1637](https://github.com/Nicolas11Leon/Tunner/pull/1637) juntos, la puerta completa pasa en local: los cuatro grupos suman 4957 pruebas sin fallos, la cobertura es del 89,00 % y pasan los cuatro archivos de integración.

Análisis, formato, tamaño de archivos y guiones de CI: sin avisos. El cambio no toca `lib/` ni `test/`, así que no altera los cuatro grupos de pruebas ni la cobertura.

- **Comprobado en la app:** no por una persona. La prueba usa la pantalla real del afinador en la app de escritorio, con una pantalla virtual.
- **Comprobado al oído, si hay sonido:** no aplica.
- **Lo que no se probó:** un micrófono físico. La entrada es una onda calculada de 440 Hz.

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
