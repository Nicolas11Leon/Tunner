# Auditoría integral de Tunner: aplicación, MCP y flujo de trabajo

## Metadatos del Documento

- **ID del Documento:** `DOC-AUDIT-2026-004`
- **Título Oficial:** `Auditoría integral de la aplicación, el servidor MCP y el flujo de trabajo`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-27`
- **Última Modificación:** `2026-12-28`
- **Fase Asociada:** `Global`
- **Revisor Principal:** `Nicolás León`
- **Versión auditada:** rama `qa`, commit `bc5003dd` (2026-12-20)
- **Documentos derivados:** [ADR-0364](../04_adrs/0364_produccion_primero_y_estudio_de_cancion.md), [UC-873](../02_use_cases/873_uc_producir_cancion_con_instrumentos_virtuales.md), [backlog conciliado](../05_implementation_plans/backlog_estudio_de_cancion_2026.md) y [plan por fases](../05_implementation_plans/plan_estudio_de_cancion_2026.md)

---

## 1. Resumen ejecutivo

Tunner tiene un motor de audio sólido y mucho terreno construido, pero todavía no permite producir una canción de principio a fin. No hay una pantalla donde crear un proyecto, añadir pistas, escribir notas en un piano roll, mezclar y exportar. Las piezas existen, repartidas en módulos que guardan la música en formatos distintos.

La mayoría de los fallos encontrados viene de tres causas:

1. **Se puede fusionar con pruebas en rojo.** 56 de los últimos 60 PR fusionados tienen al menos una comprobación fallida. La última ejecución en verde de `qa` es del 18 de diciembre.
2. **Faltan pruebas musicales justo donde más se falla.** Hay obras de referencia para detectar tonos y convertir partituras de un instrumento, pero no para los cifrados, los ritmos ni las pistas exportadas. Por eso pasa un lector de cifrados que acierta 3 de 27 acordes.
3. **«Terminado» no exige verlo funcionar en la aplicación.** 50 issues se cerraron con todo su código fuera de la app y del MCP.

```mermaid
flowchart LR
    A["Se fusiona en rojo"] --> D["Los fallos se acumulan en qa"]
    B["Faltan pruebas del contenido musical"] --> E["Acordes, ritmos y archivos incorrectos"]
    C["Terminado no incluye verlo en la app"] --> F["Funciones hechas que nadie puede usar"]
    D --> G["El usuario ve una app llena de errores"]
    E --> G
    F --> G
```

---

## 2. Qué se revisó y cómo

| Área | Cómo se comprobó |
|---|---|
| Código | Análisis estático de `lib`, `packages` y `bin`; búsqueda de duplicados, piezas sin uso y errores ocultos |
| Compilación | Linux en modo depuración y en modo final; servidor MCP nativo |
| Pruebas | Registros de CI del commit auditado y repetición local de las pruebas en rojo |
| Aplicación | Uso real en Linux a 1440 × 900 y 390 × 844 píxeles, con el sonido grabado y medido. Exportación de audio, MIDI, MusicXML y PDF |
| Afinador | Diez tonos de frecuencia conocida, dos lecturas por tono |
| MCP | Composición de ocho compases, armonización, ritmo, exportación y revisión de cada archivo generado |
| GitHub | 253 issues abiertos, 60 PR con sus comprobaciones y 300 ejecuciones de CI |
| Documentación | 1.555 archivos: numeración, estados, enlaces y relación con los PR |

---

## 3. Lo que ya funciona bien

- **Motor de audio nativo.** Al leer el código no se encontraron reservas de memoria ni bloqueos en la ruta de audio en tiempo real.
- **Afinador.** Dentro del rango del instrumento elegido, la desviación máxima fue de 0,55 cents en tonos estables.
- **Arranque.** La versión final abre su ventana en 0,7 a 1,5 segundos. En reposo usa un 4 % de un núcleo y 227 MB de memoria.
- **Conversión de partituras de un instrumento.** CI comprueba con 30 obras que pasar a MusicXML, MIDI o ABC y volver conserva las notas, y que el MusicXML cumple el esquema oficial.
- **Seguridad del MCP.** Rechazó los cuatro intentos de leer o escribir fuera de su carpeta de trabajo.
- **Base de código.** El analizador no da avisos, las compilaciones de escritorio y Android pasan en CI y hay 712 archivos de prueba.
- **Backlog previo.** Los backlogs [#1269](https://github.com/Nicolas11Leon/Tunner/issues/1269) (interfaz) y [#1500](https://github.com/Nicolas11Leon/Tunner/issues/1500) (producción) describen bien los problemas; este trabajo los aprovecha y no los sustituye.

---

## 4. Hallazgos

Gravedad: **S0** impide el objetivo del producto o muestra datos falsos; **S1** es un fallo visible o una función inaccesible; **S2** es una mejora necesaria a medio plazo.

| ID | Gravedad | Hallazgo | Respuesta |
|---|---|---|---|
| H-01 | S0 | Se fusiona con pruebas en rojo | [EST-001](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-001), [EST-002](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-002), [EST-089](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-089), [EST-005](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-005), [#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523), [#1529](https://github.com/Nicolas11Leon/Tunner/issues/1529), [#1530](https://github.com/Nicolas11Leon/Tunner/issues/1530), [#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531) |
| H-02 | S0 | No existe un lugar para producir una canción | [EST-044](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-044), [EST-045](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-045), [EST-046](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-046), [EST-048](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-048) |
| H-03 | S0 | El lector de cifrados falla en 24 de 27 acordes | [EST-022](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-022) |
| H-04 | S0 | El bajo y la batería generados caben en el 0,4 % del compás | [EST-021](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-021), [EST-023](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-023) |
| H-05 | S0 | El validador musical aprueba sin comprobar | [EST-013](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-013), [EST-024](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-024) |
| H-06 | S0 | Lo exportado no es la canción | [EST-014](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-014), [EST-013](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-013), [EST-027](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-027), [EST-028](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-028), [EST-029](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-029), [EST-057](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-057) |
| H-07 | S0 | Recién instalado, el afinador no oye una guitarra | [EST-010](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-010) |
| H-08 | S0 | Hay pérdidas de trabajo ya conocidas y sin resolver | [#1507](https://github.com/Nicolas11Leon/Tunner/issues/1507), [#1508](https://github.com/Nicolas11Leon/Tunner/issues/1508), [#1512](https://github.com/Nicolas11Leon/Tunner/issues/1512), [#1517](https://github.com/Nicolas11Leon/Tunner/issues/1517) |
| H-09 | S0 | La exigencia de documentar no se cumple | [EST-003](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-003), [EST-006](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-006), [EST-007](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-007) |
| H-21 | S0 | Los archivos del usuario acaban en carpetas distintas | [EST-012](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-012) |
| H-10 | S1 | 70 piezas terminadas que la app no usa | [EST-004](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-004), [EST-035](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-035) |
| H-11 | S1 | El modo Simple solo existe en el afinador | [EST-034](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-034), [#1271](https://github.com/Nicolas11Leon/Tunner/issues/1271) |
| H-12 | S1 | La partitura se ve a trozos y con símbolos superpuestos | [EST-047](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-047), [#1416](https://github.com/Nicolas11Leon/Tunner/issues/1416), [#1417](https://github.com/Nicolas11Leon/Tunner/issues/1417) |
| H-13 | S1 | Sin respuesta del audio del sistema, la app no abre | [EST-011](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-011) |
| H-14 | S1 | La interfaz mezcla idiomas, estilos y datos engañosos | [EST-030](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-030), [EST-031](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-031), [EST-032](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-032), [EST-033](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-033), [EST-015](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-015), [EST-019](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-019) |
| H-15 | S1 | Todo suena con un único banco básico | [EST-055](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-055), [EST-056](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-056) |
| H-16 | S1 | 36 errores se ocultan sin avisar | [EST-017](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-017), [EST-090](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-090) |
| H-17 | S1 | Las canciones de ejemplo están casi vacías | [EST-052](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-052) |
| H-22 | S1 | El tempo y los efectos de los platos DJ no actúan sobre el sonido | [EST-088](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-088) |
| H-18 | S2 | Piezas duplicadas: teoría, modelos, formatos y servidores MCP | [EST-025](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-025), [EST-044](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-044), [EST-072](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-072), [EST-080](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-080) |
| H-19 | S2 | Faltan funciones básicas de un estudio | Épicas 5 a 7 |
| H-20 | S2 | Licencias y marcas por aclarar | [EST-008](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-008), [EST-055](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-055), [EST-043](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-043) |

### H-01. Se fusiona con pruebas en rojo

```mermaid
pie showData
    title Últimos 60 PR fusionados, según sus comprobaciones
    "Con alguna comprobación en rojo" : 56
    "Todo en verde" : 4
```

- `qa` no tiene protección. De los últimos 200 PR, uno tuvo revisión y 35 se fusionaron en menos de diez minutos.
- Entre el 17 y el 21 de diciembre, 119 de las 132 ejecuciones de `qa` se cancelaron al llegar la siguiente fusión, así que la mayoría de los cambios nunca se verificó.
- Cuando falla un grupo de pruebas, GitHub omite el trabajo que revisa análisis, formato, tamaño y cobertura (`ci.yml:290-292`).

Estado de las pruebas en rojo del commit auditado:

| Prueba | En CI | Repetida en local | Causa |
|---|---|---|---|
| Iconos del sistema de diseño (dos comprobaciones) | Falla | Falla | 156 iconos directos frente a un máximo de 149, y 2 en un módulo que no debe tener ninguno |
| Registrador inyectado | Falla | Falla | `studio_composition_root.dart` usa el registrador global |
| Mezcla continua de dos platos DJ | Falla | Pasa | Intermitente: cinco bloques seguidos en silencio en CI |
| Captura del afinador (integración) | Falla | No repetida | Busca un botón que solo existe en modo Pro, y el modo inicial ahora es Simple |

Los cuatro arreglos están en los PR [1634](https://github.com/Nicolas11Leon/Tunner/pull/1634), [1635](https://github.com/Nicolas11Leon/Tunner/pull/1635), [1636](https://github.com/Nicolas11Leon/Tunner/pull/1636) y [1637](https://github.com/Nicolas11Leon/Tunner/pull/1637). Queda otra prueba que falla en torno a una de cada cien ejecuciones, la de acordes (`chord_truth_corpus_test.dart`), según los datos del expediente de [#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523). [EST-089](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-089) la corrige antes de proteger `qa`.

### H-02. No existe un lugar para producir una canción

- Las seis pestañas son Inicio, Afinador, Aprender, Rack Modular, Partituras y Consola DJ. Ninguna reúne la canción completa.
- La línea de tiempo está dentro de la Bóveda y se abre en una ventana aparte. Empieza con cuatro pistas (dos de DJ, una de partitura y una de sonidos) y solo añade otra al grabar una toma (`timeline_project_entity.dart:11`, `media_vault_overdub.dart:178`).
- El menú Archivos permite crear una partitura en blanco, con título, compás y tempo. No permite elegir instrumentos ni pistas.
- No hay piano roll: en el código solo existe un icono con ese nombre.
- La música se guarda en al menos cinco modelos distintos: `FullSongScore`, `HierarchicalScore`, `SongPackage`, `TimelineProjectEntity` y `MultiTrackSessionEntity`. Además, los dos formatos `.tunner` en uso no se entienden entre sí, y por eso Archivo no abre los proyectos del rack ([#1508](https://github.com/Nicolas11Leon/Tunner/issues/1508)).

### H-03. El lector de cifrados falla en 24 de 27 acordes

`ChordSymbol.parse` pasa el texto a minúsculas antes de distinguir `M7` (mayor) de `m7` (menor), y no añade todas las notas de cada acorde (`chord_symbol.dart:79-122`). Se comparó cada cifrado con sus notas esperadas, contadas en semitonos desde la fundamental:

| Cifrado | Esperado | Obtenido | | Cifrado | Esperado | Obtenido |
|---|---|---|---|---|---|---|
| C | 0 4 7 | 0 | | Cm7b5 | 0 3 6 10 | **Correcto** |
| Cm | 0 3 7 | 0 3 | | F#m7b5 | 0 3 6 10 | **Correcto** |
| Cmaj | 0 4 7 | 0 3, menor | | Caug | 0 4 8 | Rechazado |
| C5 | 0 7 | **Correcto** | | C+ | 0 4 8 | Rechazado |
| C6 | 0 4 7 9 | Rechazado | | Csus2 | 0 2 7 | Rechazado |
| Cm6 | 0 3 7 9 | 0 3 | | Csus4 | 0 5 7 | 0 5 |
| C7 | 0 4 7 10 | 0 10 | | C7sus4 | 0 5 7 10 | 0 5 10 |
| Cmaj7 | 0 4 7 11 | 0 11 | | Cadd9 | 0 2 4 7 | 0 2 4 |
| CM7 | 0 4 7 11 | 0 3 10, menor | | C9 | 0 2 4 7 10 | Rechazado |
| Cm7 | 0 3 7 10 | 0 3 10 | | Cmaj9 | 0 2 4 7 11 | 0 3, menor |
| C-7 | 0 3 7 10 | 0 3 10 | | Cm9 | 0 2 3 7 10 | 0 3 |
| CmMaj7 | 0 3 7 11 | 0 3 11 | | C7b9 | 0 1 4 7 10 | 0 10 |
| Cdim | 0 3 6 | Rechazado | | C7#9 | 0 3 4 7 10 | 0 10 |
| Cdim7 | 0 3 6 9 | 0 3 6 10 | | | | |

Las pruebas actuales pasan porque solo revisan la fundamental y, en un caso, el bajo (`a2_us_3_3_chord_symbol_roman_test.dart:7-33`). Ninguna compara las notas del acorde con las esperadas. En `CM7`, `Cmaj` y `Cmaj9` el error cambia el carácter de la música: un acorde mayor se convierte en menor.

### H-04. El bajo y la batería generados caben en el 0,4 % del compás

Conviven dos unidades de tiempo con el mismo nombre. Para un compás de 4/4, `totalTicks` vale 16 en `score_tree.dart:67` y 3.840 en `time_signature.dart:216`. El generador de ritmos usa la primera (`groove_generator_engine.dart:140` y `:246`), de modo que todas las notas del compás suenan casi a la vez, justo al principio. El validador da ese compás por bueno. Hay 75 usos de `totalTicks` que pueden sufrir la misma confusión.

### H-05. El validador musical aprueba sin comprobar

En `notation_handlers_measure_ops.dart:436-437` el resultado es una copia de la opción recibida:

```dart
final voiceLeadingValid = checkVoiceLeading;
final spellingValid = checkSpelling;
```

Dos voces en quintas y octavas paralelas salen como «válidas». Si se pide no comprobar la ortografía, la partitura entera sale como «no válida». Para una IA que debe componer con fundamento, este dato es peor que no tener validador.

### H-06. Lo exportado no es la canción

Desde la app se exportó el Canon en Re Mayor. Desde el MCP, piezas de tres a seis instrumentos.

| Archivo | Desde la app | Desde el MCP |
|---|---|---|
| Pistas separadas | **Inventadas a partir de la segunda** (ver abajo) | Copias idénticas de la mezcla, o cuatro pistas fijas que no corresponden a la canción |
| Mezcla | Estéreo, 44,1 kHz y 16 bits. Incluye las pistas inventadas y se guarda en dos carpetas | `tunner_render` da un archivo mono |
| MIDI | Solo la melodía, con el programa 0 | Todas las pistas con el programa 0, salvo que se indique otro a mano en `tunner_export_midi`. `tunner_render` deja la batería en el canal 3 y responde que está en el 10; `tunner_export_midi` la pone bien |
| MusicXML | Una sola parte, con el título de la obra como nombre | Seis instrumentos en una sola parte, con claves erróneas, sin acordes y sin compositor |
| PDF | Legible, con título y compositor. Falta la armadura y solo lleva la melodía | Seis pentagramas reunidos en uno, ilegible y sin título |
| ABC | No se probó | Pierde el título y el compositor |

**Pistas inventadas.** El exportador no mira qué notas tiene cada pista (`stem_export_orchestration_operations.dart:124-146`). A la segunda le pone un acorde mayor sobre la primera nota de cada compás, y desde la tercera repite la melodía. Medido en los archivos:

| Pista del Canon en Re Mayor | Qué se oye |
|---|---|
| Violín principal | La melodía, correcta |
| Bajo continuo | Fa# mayor en el primer compás y Si mayor en el segundo, dos acordes ajenos a Re mayor |
| Clave, armonía | La misma melodía del violín |

En el MCP, además, `instrumentMap` figura en la herramienta, pero ningún código lo lee. Existe un exportador MIDI que asigna bien instrumentos y canales (`canonical_midi_exporter_full_song.dart:95-119`). Solo lo usa una herramienta del MCP, cuando recibe la partitura completa en JSON.

### H-07. Recién instalado, el afinador no oye una guitarra

El instrumento inicial es la flauta y el detector descarta todo lo que queda fuera de 261,6 a 2.093 Hz. Con tonos de 82,4, 110 y 196,5 Hz la pantalla muestra «Esperando audio», igual que si no hubiera sonido. Es la primera impresión de cualquier guitarrista, bajista o cantante grave, y contradice la regla del proyecto de cubrir todos los registros (`AGENTS.md`, apartado 4.1).

### H-08. Hay pérdidas de trabajo ya conocidas y sin resolver

El backlog de producción describe cuatro casos P0: guardar en el rack puede sustituir otra obra ([#1507](https://github.com/Nicolas11Leon/Tunner/issues/1507)), los paquetes `.tunner` del rack no se abren desde Archivo ([#1508](https://github.com/Nicolas11Leon/Tunner/issues/1508)), grabar una segunda toma pierde el acompañamiento ([#1512](https://github.com/Nicolas11Leon/Tunner/issues/1512)) y el máster exportado desde la Bóveda pierde el estéreo ([#1517](https://github.com/Nicolas11Leon/Tunner/issues/1517)). Esta auditoría no los reprodujo; los acepta y los pone al principio.

### H-09. La exigencia de documentar no se cumple

- De los últimos 94 PR de código fusionados, 1 tocó la carpeta `docs/`. Hasta la versión 1.1.0 la documentación acompañaba al código; después, casi nunca.
- Hay 6 números de ADR y 11 de casos de uso repetidos, y 7 ADR sin número.
- Los planes están en cuatro carpetas distintas, y unos 140 siguen «En Progreso».
- 66 enlaces internos están rotos y 27 documentos apuntan a rutas de un equipo concreto.
- El protocolo termina en el PR: no pide registrar el análisis, los resultados de las pruebas ni los arreglos.

### H-10. 70 piezas terminadas que la app no usa

Son 30 archivos de interfaz ([anexo A](#anexo-a-piezas-de-interfaz-sin-uso)) y 40 de motor ([anexo B](#anexo-b-piezas-de-motor-sin-uso)). 68 tienen pruebas, pero ni la app ni el MCP las usan. Varias resuelven problemas de esta misma lista: la partitura continua, el medidor de nivel, el uso de varios bancos de sonido, la exportación desde el motor nativo y el migrador de proyectos.

- **50 issues se cerraron el 18 de diciembre con todo su código fuera de la app y del MCP.** Se comprobó siguiendo las importaciones desde `lib/main.dart` y `bin/`. Alguno puede tener una alternativa equivalente en la app; [EST-035](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-035) lo revisa uno a uno.
- Los issues abiertos nombran 36 de las 70 piezas. Las otras 34 no figuran en ninguno.
- Conectar lo que ya está escrito suele costar menos que rehacerlo, así que cada épica empieza por revisar estos anexos.

### H-11. El modo Simple solo existe en el afinador

El modo Simple es el inicial desde el [PR 1499](https://github.com/Nicolas11Leon/Tunner/pull/1499), pero solo lo lee la pantalla del afinador, que además es el único lugar donde se puede cambiar. El botón general se fusionó sin conectarlo a ninguna pantalla. Un usuario nuevo ve, por tanto, la interfaz Pro completa en los demás módulos.

### H-12. La partitura se ve a trozos y con símbolos superpuestos

Se muestra un solo compás cada vez. La clave se superpone a la indicación de compás y la armadura no aparece: en Re mayor se escriben los sostenidos nota a nota. Alrededor hay unas siete barras de herramientas, y en el móvil la barra de reproducción tapa la fila de pistas.

### H-13. Sin respuesta del audio del sistema, la app no abre

El motor se inicia antes de mostrar la ventana y en el mismo hilo (`tunner_audio_engine.c:289-294`). Con el servidor de audio sin responder, la ventana no apareció en 27 segundos. Ocurre, por ejemplo, con un dispositivo bloqueado o un servicio de audio caído.

### H-14. La interfaz mezcla idiomas, estilos y datos engañosos

- Español e inglés aparecen juntos en casi todas las pantallas. El único catálogo de traducción tiene ocho textos y nadie lo usa.
- 525 tamaños de letra son de 10 píxeles o menos, y muchos iconos oscuros apenas se ven sobre el fondo negro. El arreglo de contraste de [#1274](https://github.com/Nicolas11Leon/Tunner/issues/1274) se hizo en una pieza que la app no usa.
- Los ajustes, el catálogo de temas y el mezclador usan tres estilos de ventana distintos.
- El inicio no ofrece crear un proyecto y muestra datos técnicos a un usuario nuevo.
- El medidor maestro enseña la ganancia y no el nivel, por lo que marca 0,0 dB en silencio.
- La barra lateral indica «REC» cuando solo está activo el afinador ([#1284](https://github.com/Nicolas11Leon/Tunner/issues/1284)), y la versión visible es siempre «v1.0.0».
- En la Bóveda, los controles de cuenta previa y grabación tienen otro estilo y pisan el botón de detener. Además, la búsqueda con Ctrl+K no se abrió allí, y en el resto de la app «exportar» solo encuentra la orden de importar.

### H-15. Todo suena con un único banco básico

El sonido sale de un banco de 6 MB, con los dos canales idénticos y un timbre único en la reproducción de partituras. Para producción musical es la limitación que más se nota al escuchar. El servicio para usar varios bancos ya está escrito, sin conectar.

### H-16. 36 errores se ocultan sin avisar

36 bloques `catch` de `lib/` descartan el error sin registrarlo. Explican parte de los fallos que se perciben como «no pasa nada al pulsar».

Otros avisos no llegan al registro de la sesión: los del sintetizador, el detector de altura, la grabadora y el guardado van a un registrador global, y los del importador y el acceso a archivos se pierden.

### H-17. Las canciones de ejemplo están casi vacías

El Canon en Re Mayor tiene 2 compases y 8 notas de melodía. Sus pistas de bajo y armonía aparecen en el mezclador, pero no contienen notas (`song_decomposer_service.dart:79-162`). Al exportar, la app las rellena con las pistas inventadas de H-06.

### H-18. Piezas duplicadas

- 26 archivos de teoría están copiados entre `packages/tunner_core` y `lib/core/domain/theory`, y 3 ya son distintos. La app no importa el paquete.
- Hay dos servidores MCP. El conjunto completo tiene 192 herramientas, unos 27.000 tokens solo para describirlas; el de composición, 21 herramientas y unos 4.000 tokens.
- 95 archivos dependen de `TunerViewModel`, que reúne afinador, partitura, reproducción, grabación y preferencias.
- 26 archivos superan las 700 líneas que fija el proyecto.

### H-19. Faltan funciones básicas de un estudio

| Función | Estado | Fase |
|---|---|---|
| Proyecto de canción con pistas libres | No existe | 2 |
| Piano roll | No existe | 2 |
| Un instrumento por pista | No funciona | 2 |
| Mezclador de la canción | Parcial, en dos ventanas distintas ([#1353](https://github.com/Nicolas11Leon/Tunner/issues/1353)) | 2 |
| Exportar pistas separadas | Los archivos no contienen las notas de cada pista (H-06) | 0 y 2 |
| Teclado MIDI por USB | La consola DJ sabe interpretar los mensajes, pero nada se los envía | 3 |
| Automatización por pista | No existe; el panel con ese nombre contiene rutinas de práctica | 3 |
| Efectos por pista | En el rack. En la consola DJ solo actúan el ecualizador y el filtro (H-22) | 0 y 3 |
| Compensación de latencia | Existe al grabar en la Bóveda; falta para los efectos | 3 |
| Secuenciador por pasos | La lógica está escrita, sin pantalla | 3 |
| Plugins de terceros (CLAP, VST3) | No existe | 3 |

### H-20. Licencias y marcas por aclarar

- La carta del producto dice MIT y el proyecto se publica con AGPL v3.
- El banco `TimGM6mb.sf2` declara GPL 2.0, sin «o posterior». Conviene confirmar si puede distribuirse junto a un programa AGPL v3; cambiarlo por uno mejor resolvería a la vez la duda y el sonido.
- Temas y paneles usan nombres de otros productos, como «Neve 88RS», «Nord Electro», «Logic Pro Macro Rack» o «Flujo Dorico».

### H-21. Los archivos del usuario acaban en carpetas distintas

Las partituras, tomas y presets se guardan en `Documents/TunnerProjects`, una ruta en inglés escrita a mano (`local_disk_studio_file_system_repository.dart:87-89`). Los ajustes, los proyectos del rack y otra copia del audio exportado van a la carpeta de documentos del sistema. En un equipo en español son dos carpetas distintas, y el usuario no encuentra parte de su trabajo.

En Android el riesgo es mayor. Si el sistema no define la variable `HOME`, algo habitual allí, la app crea una carpeta temporal nueva en cada arranque (`:93`), y lo guardado dejaría de verse al volver a abrirla. Esto se deduce del código; no se probó en un dispositivo.

### H-22. El tempo y los efectos de los platos DJ no actúan sobre el sonido

Este fallo no salió en la auditoría del 27 de diciembre, que daba por buenos los efectos de la consola. Apareció al arreglar [#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523) y se añadió el día 28, después de medirlo en el motor con un tono de 440 Hz y bloques de 256 muestras:

| Orden | Pistas 0 y 3 | Pistas 7 y 8, las de los platos |
|---|---|---|
| Tempo a 1,25, sin bloqueo de tono | Sube a 550 Hz y queda en silencio en 0,7 segundos | Sin cambio |
| Tempo a 1,25, con bloqueo de tono | Conserva los 440 Hz, con cortes desde 1,7 segundos | Sin cambio |
| Cambio de tonalidad, con bloqueo de tono | Sin cambio | Sin cambio |
| Delay y los cinco Beat FX | Cambia | Sin cambio |
| Ecualizador y filtro | Cambia | Cambia |

- **Por qué no se oye.** El motor solo crea el tempo, el delay y los Beat FX para las cuatro primeras pistas (`tunner_audio_engine.c:143`). Los platos usan la 7 y la 8 (`dj_deck_audio_service.dart:39-40`) desde el [PR 609](https://github.com/Nicolas11Leon/Tunner/pull/609), del 7 de diciembre. Las órdenes se descartan sin error.
- **Por qué se corta en las otras.** En cada bloque el motor pide 32 o 64 muestras más de las que usa (`tunner_audio_engine_mix.c:277` y `:308`), y el sobrante se acumula hasta desbordar el búfer. En una copia del motor sin ese margen, los cortes no aparecieron en ocho segundos.
- **Por qué no lo ven las pruebas.** Las de tempo y Beat FX miden la pista 0, y las de tempo siempre con el bloqueo de tono (`dsp07_wsola_quality_test.dart:116`, `beat_fx_test.c:134`).

---

## 5. Estado por módulo

«Probado en vivo» indica si se usó en la aplicación durante esta auditoría. Los issues abiertos salen de los backlogs existentes.

| Módulo | Carril | Líneas | Probado en vivo | Issues abiertos | Situación |
|---|---|---:|---|---:|---|
| `audio_synthesizer` | Producción | 15.831 | Parcial | 6 | Suena, pero con un solo banco básico (H-15) |
| `harmony_chords` | Producción | 1.186 | Sí, por MCP | 0 | Acordes y ritmos incorrectos (H-03, H-04) |
| `instrument` | Producción | 10.113 | No | 6 | Seis instrumentos virtuales terminados y sin acceso ([#1449](https://github.com/Nicolas11Leon/Tunner/issues/1449)) |
| `media_vault` | Producción | 8.160 | Parcial | 18 | Contiene la única línea de tiempo, que empieza con cuatro pistas |
| `mixer` | Producción | 309 | Parcial | 6 | Dos ventanas de mezcla duplicadas ([#1353](https://github.com/Nicolas11Leon/Tunner/issues/1353)) |
| `modular_rack` | Producción | 9.777 | Parcial | 6 | Muestra un instrumento y una nota que no corresponden; 15 piezas sin conectar |
| `persistence` | Producción | 1.302 | No | 1 | Recuperación tras un cierre sin comprobar ([#1510](https://github.com/Nicolas11Leon/Tunner/issues/1510)) |
| `practice_recorder` | Producción | 4.789 | No | 8 | Tomas sin carpeta clara ([#1315](https://github.com/Nicolas11Leon/Tunner/issues/1315)) y segunda capa sin acompañamiento ([#1512](https://github.com/Nicolas11Leon/Tunner/issues/1512)) |
| `project_format` | Producción | 1.370 | Parcial, por MCP | 2 | Archivo no abre los proyectos que guarda el rack ([#1508](https://github.com/Nicolas11Leon/Tunner/issues/1508)) |
| `vocal_autotune` | Producción | 3.534 | No | 7 | Ventana de 1.175 líneas por dividir ([#1324](https://github.com/Nicolas11Leon/Tunner/issues/1324)) |
| `score_editor` | Notación | 2.987 | Parcial | 6 | Unas siete barras alrededor de un solo compás |
| `sheet_music` | Notación | 6.848 | Sí | 8 | Un compás a la vez y símbolos superpuestos (H-12) |
| `song_library` | Notación | 7.455 | Parcial | 5 | Ejemplos casi vacíos (H-17) |
| `transcription` | Notación | 3.346 | No | 5 | Sin medir con voz real |
| `universal_importer` | Notación | 16.601 | Parcial, por MCP | 4 | Exportaciones incompletas (H-06) |
| `dj_console` | DJ | 31.805 | Parcial | 13 | El tempo y los efectos de los platos no suenan (H-22); demasiados controles a la vez |
| `acoustic_lab` | Práctica y aprendizaje | 941 | No | 5 | Sus textos anuncian más de lo que analiza ([#1384](https://github.com/Nicolas11Leon/Tunner/issues/1384)) |
| `chord_analyzer` | Práctica y aprendizaje | 3.562 | No | 5 | Muestra «conectado» y un acorde por defecto sin señal ([#1388](https://github.com/Nicolas11Leon/Tunner/issues/1388)) |
| `drone` | Práctica y aprendizaje | 1.040 | No | 5 | Sin hallazgos nuevos |
| `ear_training` | Práctica y aprendizaje | 2.687 | No | 4 | Empieza a sonar solo al abrirse ([#1468](https://github.com/Nicolas11Leon/Tunner/issues/1468)) |
| `exercise_generator` | Práctica y aprendizaje | 973 | No | 3 | El ejercicio generado no llega a la partitura ([#1473](https://github.com/Nicolas11Leon/Tunner/issues/1473)) |
| `guided_lessons` | Práctica y aprendizaje | 4.727 | No | 3 | Controles de desarrollo a la vista ([#1464](https://github.com/Nicolas11Leon/Tunner/issues/1464)) |
| `harmonic_tutor` | Práctica y aprendizaje | 1.961 | No | 4 | Corrección de [#1392](https://github.com/Nicolas11Leon/Tunner/issues/1392) pendiente de comprobar en la app |
| `metronome` | Práctica y aprendizaje | 1.324 | Sí | 5 | Cuenta previa correcta, en pantalla y al oído |
| `pedagogy` | Práctica y aprendizaje | 2.470 | No | 4 | Motores terminados sin pantalla ([#1484](https://github.com/Nicolas11Leon/Tunner/issues/1484), [#1485](https://github.com/Nicolas11Leon/Tunner/issues/1485), [#1486](https://github.com/Nicolas11Leon/Tunner/issues/1486)) |
| `pedagogy_profiles` | Práctica y aprendizaje | 1.074 | No | 5 | Sin hallazgos nuevos |
| `pedagogy_report` | Práctica y aprendizaje | 2.121 | No | 0 | Sus issues están junto a los de perfiles ([#1476](https://github.com/Nicolas11Leon/Tunner/issues/1476)) |
| `practice_evaluator` | Práctica y aprendizaje | 1.794 | No | 0 | Sus issues están junto a los de perfiles ([#1476](https://github.com/Nicolas11Leon/Tunner/issues/1476)) |
| `tuner` | Práctica y aprendizaje | 18.981 | Sí | 7 | Preciso, pero limitado al rango del instrumento (H-07) |
| `audio_onboarding` | Plataforma | 307 | Sí | 5 | Funciona; usa otro estilo visual ([#1291](https://github.com/Nicolas11Leon/Tunner/issues/1291)) |
| `customization` | Plataforma | 1.210 | Sí | 5 | Dos de los seis temas usan nombres de marcas (H-20) |
| `navigation` | Plataforma | 9.957 | Sí | 9 | Tres formas de navegar y ninguna «Nueva canción» |
| `workspaces` | Plataforma | 5.199 | Parcial | 6 | Botones duplicados y nombres internos a la vista |

Además hay issues abiertos en áreas comunes: sistema de diseño (6), archivos y terminal (6), consola maestra (6), canales (4), integración continua (4).

---

## 6. Decisiones del creador

Estas decisiones se tomaron el 27 de diciembre de 2026 y quedan registradas en el [ADR-0364](../04_adrs/0364_produccion_primero_y_estudio_de_cancion.md):

1. La producción musical es la prioridad. El aprendizaje, origen del proyecto, se mantiene.
2. Todos los módulos mejoran a la vez.
3. La pantalla central es el Estudio de canción.
4. La IA por MCP es la única función que podrá usar internet, y llega cuando la producción tenga primer nivel.
5. El primer hito es una canción con instrumentos virtuales, de principio a fin.
6. Todo se documenta: ADR, trade-offs, issues, épicas, drivers, killers y todos los tipos de diagrama que apliquen.
7. `qa` queda protegida para todos: sin CI en verde no se fusiona.
8. La interfaz sale en español e inglés.

---

## 7. Límites de esta auditoría

- La aplicación se probó solo en Linux. Windows, macOS, Android e iOS quedan pendientes, y lo que se dice de Android sale de leer el código.
- 16 de los 33 módulos no se usaron en vivo; [EST-018](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-018) cubre ese hueco.
- No se midió si cada mando cambia el sonido. Por eso se escapó H-22.
- No se probaron la transcripción de audio, la conexión del MCP con la app abierta, la grabación con un micrófono real, la consola DJ con un controlador ni la exportación ABC desde la app.
- La batería completa de pruebas no se repitió en local: se usaron los registros de CI y se repitieron tres de las cuatro pruebas en rojo.
- El tablero de proyectos de GitHub no se pudo revisar por falta de permiso de lectura.

---

## Anexo A. Piezas de interfaz sin uso

La app no importa 25 de estos archivos. Importa los otros cinco, pero no usa el componente indicado. La última columna señala el issue que puede conectar cada pieza.

| Componente | Archivo, dentro de `lib/` | Dónde encaja |
|---|---|---|
| `StudioMetricDisplay` | `core/design_system/atoms/studio_metric_display.dart` | Por decidir en [EST-035](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-035) |
| `StudioVuMeter` | `core/design_system/molecules/studio_vu_meter.dart` | [EST-015](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-015) |
| `StudioWorkbenchShell` | `core/design_system/organisms/studio_workbench_shell.dart` | [EST-045](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-045) |
| `ResponsiveStudioPane` | `core/design_system/presentation/responsive_studio_breakpoint.dart` | [#1275](https://github.com/Nicolas11Leon/Tunner/issues/1275) |
| `StudioAdvancedSection` | `core/design_system/presentation/studio_advanced_section.dart` | [#1270](https://github.com/Nicolas11Leon/Tunner/issues/1270) y [EST-034](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-034) |
| `StudioDragGhostPreview` | `core/design_system/presentation/studio_drag_ghost_preview.dart` | [#1276](https://github.com/Nicolas11Leon/Tunner/issues/1276) |
| `StudioExperienceModeToggle` | `core/design_system/presentation/studio_experience_mode_toggle.dart` | [#1271](https://github.com/Nicolas11Leon/Tunner/issues/1271) |
| `StudioResourceStatusPill` | `core/design_system/presentation/studio_resource_status_pill.dart` | [#1276](https://github.com/Nicolas11Leon/Tunner/issues/1276) |
| `StudioThemeVisualAudit` | `core/design_system/presentation/studio_theme_visual_audit.dart` | [#1274](https://github.com/Nicolas11Leon/Tunner/issues/1274), [#1311](https://github.com/Nicolas11Leon/Tunner/issues/1311) |
| `StudioTypographyLegibilityGuard` | `core/design_system/presentation/studio_typography_legibility_guard.dart` | [#1274](https://github.com/Nicolas11Leon/Tunner/issues/1274) |
| `StudioUiScaleScope` | `core/design_system/presentation/studio_ui_scale_scope.dart` | [#1275](https://github.com/Nicolas11Leon/Tunner/issues/1275) |
| `StudioKeyboardDndNavigator`, `StudioDropUndoToastBanner` | `core/drag_drop/presentation/studio_keyboard_dnd_navigator.dart` | [#1301](https://github.com/Nicolas11Leon/Tunner/issues/1301) |
| `StudioDslTerminalPanelWidget` | `core/terminal/presentation/studio_dsl_terminal_panel_widget.dart` | [#1306](https://github.com/Nicolas11Leon/Tunner/issues/1306) |
| `GarageBandMultiInstrumentHubWidget` | `features/instrument/presentation/garageband_multi_instrument_hub_widget.dart` | [#1449](https://github.com/Nicolas11Leon/Tunner/issues/1449) |
| `VaultAbMixComparator` | `features/media_vault/presentation/vault_ab_mix_comparator.dart` | [#1414](https://github.com/Nicolas11Leon/Tunner/issues/1414), [#1534](https://github.com/Nicolas11Leon/Tunner/issues/1534) |
| `AdsrCurvePainter` | `features/modular_rack/presentation/adsr_envelope_module.dart` | [#1460](https://github.com/Nicolas11Leon/Tunner/issues/1460) |
| `CatenaryPatchCableLayer` | `features/modular_rack/presentation/catenary_patch_cable_painter.dart` | [#1459](https://github.com/Nicolas11Leon/Tunner/issues/1459) |
| `ModuleDspCpuBadge` | `features/modular_rack/presentation/module_dsp_cpu_badge.dart` | [#1459](https://github.com/Nicolas11Leon/Tunner/issues/1459) |
| `OscilloscopeXyPainter` | `features/modular_rack/presentation/oscilloscope_xy_module.dart` | [#1460](https://github.com/Nicolas11Leon/Tunner/issues/1460) |
| `ScoreQuickInputBar` | `features/score_editor/presentation/score_quick_input_bar.dart` | [#1423](https://github.com/Nicolas11Leon/Tunner/issues/1423) |
| `ScorePrintPreviewModal` | `features/sheet_music/presentation/modals/score_print_preview_modal.dart` | [#1421](https://github.com/Nicolas11Leon/Tunner/issues/1421) |
| `ScoreChordSymbolStrip` | `features/sheet_music/presentation/score_chord_symbol_strip.dart` | [#1420](https://github.com/Nicolas11Leon/Tunner/issues/1420) |
| `ScoreContinuousScrollView` | `features/sheet_music/presentation/score_continuous_scroll_bar.dart` | [#1416](https://github.com/Nicolas11Leon/Tunner/issues/1416) |
| `ScoreLoopDragBar` | `features/sheet_music/presentation/score_loop_drag_overlay.dart` | [#1418](https://github.com/Nicolas11Leon/Tunner/issues/1418) |
| `ScoreLyricsStrip` | `features/sheet_music/presentation/score_lyrics_strip.dart` | [#1420](https://github.com/Nicolas11Leon/Tunner/issues/1420) |
| `SlurTieBezierPainter` | `features/sheet_music/presentation/slur_tie_bezier_painter.dart` | [#1420](https://github.com/Nicolas11Leon/Tunner/issues/1420) |
| `SynchronizedTablatureStrip` | `features/sheet_music/presentation/synchronized_tablature_strip.dart` | [#1420](https://github.com/Nicolas11Leon/Tunner/issues/1420) |
| `MicrotonalScaleModal` | `features/tuner/presentation/modals/microtonal_scale_modal.dart` | [#1366](https://github.com/Nicolas11Leon/Tunner/issues/1366) |
| `InteractiveFretboardWidget` | `features/tuner/presentation/widgets/interactive_fretboard_widget.dart` | [#1366](https://github.com/Nicolas11Leon/Tunner/issues/1366) |
| `VocalVibratoPracticeCard` | `features/tuner/presentation/widgets/vocal_vibrato_practice_card.dart` | [#1366](https://github.com/Nicolas11Leon/Tunner/issues/1366) |

---

## Anexo B. Piezas de motor sin uso

Ningún archivo de `lib/` ni de `bin/` importa los 40 de esta tabla. No se cuentan los dobles de prueba ni los archivos que solo reenvían a otro.

| Archivo, dentro de `lib/` | Qué es | Dónde encaja |
|---|---|---|
| `core/design_system/domain/global_shortcut_registry.dart` | Atajos de teclado, con detección de conflictos | [#1282](https://github.com/Nicolas11Leon/Tunner/issues/1282) |
| `core/design_system/domain/studio_layout_proportions.dart` | Tamaños de panel que se guardan | [EST-045](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-045) |
| `core/design_system/domain/studio_localization_catalog.dart` | Ocho textos en español e inglés | [EST-030](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-030) |
| `core/design_system/domain/studio_notification_center.dart` | Avisos con historial de errores | [EST-017](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-017) |
| `core/docking/domain/studio_panel_descriptor.dart` | Descripción de un panel separable | [EST-045](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-045) |
| `core/drag_drop/infrastructure/desktop_external_os_file_drop_adapter.dart` | Arrastrar archivos desde el sistema | [#1302](https://github.com/Nicolas11Leon/Tunner/issues/1302) |
| `core/dsl/domain/tunner_dsl_compiler.dart` | Compilador del lenguaje de texto de Tunner | [#1306](https://github.com/Nicolas11Leon/Tunner/issues/1306) |
| `features/audio_synthesizer/data/multi_soundfont_bank_service.dart` | Varios bancos de sonido a la vez, por canal | [EST-056](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-056) |
| `features/audio_synthesizer/data/patchbay_audio_sink.dart` | Salida de audio del panel de conexiones | [EST-054](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-054) |
| `features/audio_synthesizer/data/tiny_soundfont_voice_pool_ffi.dart` | Estado de las voces del sintetizador nativo | [EST-081](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-081) |
| `features/audio_synthesizer/domain/native_offline_bounce_service.dart` | Exportación directa desde el motor nativo | [EST-054](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-054) |
| `features/dj_console/data/dj_midi_profile_persistence_service.dart` | Guardado de los perfiles MIDI | [#1525](https://github.com/Nicolas11Leon/Tunner/issues/1525) |
| `features/media_vault/data/tunner_project_archive_codec.dart` | Paquete `.tunnerproj` con los audios dentro | [#1509](https://github.com/Nicolas11Leon/Tunner/issues/1509) |
| `features/media_vault/data/vault_batch_import_queue.dart` | Importación de carpetas completas | [#1534](https://github.com/Nicolas11Leon/Tunner/issues/1534) |
| `features/media_vault/domain/clip_loudness_normalizer.dart` | Volumen de un clip, sin modificar el archivo | [EST-065](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-065) |
| `features/media_vault/domain/clip_silence_auto_trimmer.dart` | Recorte automático de silencios | [EST-065](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-065) |
| `features/media_vault/domain/vault_punch_in_out_engine.dart` | Grabación automática entre dos marcas | [#1534](https://github.com/Nicolas11Leon/Tunner/issues/1534) y [EST-065](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-065) |
| `features/media_vault/domain/vault_smart_collection_filter.dart` | Colecciones según criterios | [#1534](https://github.com/Nicolas11Leon/Tunner/issues/1534) |
| `features/modular_rack/domain/analog_saturator_2x.dart` | Saturador | [EST-062](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-062) |
| `features/modular_rack/domain/bpm_synced_lfo_module.dart` | Modulación al ritmo del tempo | [EST-062](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-062) |
| `features/modular_rack/domain/karplus_strong_fractional_synth.dart` | Síntesis de cuerda pulsada | [EST-056](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-056) |
| `features/modular_rack/domain/modular_dj_cv_bridge.dart` | Conexión del rack con la consola DJ | Por decidir en [EST-035](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-035) |
| `features/modular_rack/domain/modular_factory_presets.dart` | Ajustes de fábrica de los módulos | Por decidir en [EST-035](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-035) |
| `features/modular_rack/domain/modular_step_sequencer_16.dart` | Secuenciador de 16 pasos | [EST-064](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-064) |
| `features/modular_rack/domain/multimode_svf_filter.dart` | Filtro con varios modos | [EST-062](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-062) |
| `features/modular_rack/domain/polyphonic_arpeggiator.dart` | Arpegiador | [EST-064](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-064) |
| `features/modular_rack/domain/rack_reorder_controller.dart` | Reordenar módulos arrastrando | [EST-062](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-062) |
| `features/modular_rack/domain/stereo_bbd_chorus_flanger.dart` | Coro y flanger | [EST-062](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-062) |
| `features/modular_rack/domain/vocal_harmonizer_engine.dart` | Armonías para la voz | Por decidir en [EST-035](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-035) |
| `features/pedagogy/data/pedagogy_progress_pdf_report.dart` | Informe de progreso en PDF | Por decidir en [EST-035](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-035) |
| `features/pedagogy/data/vocal_evaluation_crypto_service.dart` | Huella de las evaluaciones de voz | Por decidir en [EST-035](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-035) |
| `features/pedagogy/domain/call_and_response_improvisation_engine.dart` | Improvisación guiada | [#1485](https://github.com/Nicolas11Leon/Tunner/issues/1485) |
| `features/pedagogy/domain/etude_multitrack_stem_mixer.dart` | Acompañamiento de los estudios por pistas | [#1486](https://github.com/Nicolas11Leon/Tunner/issues/1486) |
| `features/pedagogy/domain/exotic_modes_scale_library.dart` | Biblioteca de escalas y modos | [#1486](https://github.com/Nicolas11Leon/Tunner/issues/1486) |
| `features/pedagogy/domain/melodic_rhythmic_dictation_evaluator.dart` | Corrección de dictados | [#1485](https://github.com/Nicolas11Leon/Tunner/issues/1485) |
| `features/pedagogy/domain/sight_reading_exercise_generator.dart` | Ejercicios de lectura a primera vista | [#1484](https://github.com/Nicolas11Leon/Tunner/issues/1484) |
| `features/project_format/data/tunner_project_file_migrator.dart` | Actualización de proyectos `.tunner` antiguos | [EST-044](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-044) |
| `features/sheet_music/domain/score_sequencer_adapter.dart` | Paso de la partitura al secuenciador exacto | [EST-048](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-048) |
| `features/sheet_music/domain/smufl_clef_mapping.dart` | Claves de Do y de percusión | [EST-047](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-047) |
| `features/song_library/data/alexandria_library_file_exporter.dart` | Exportación de la biblioteca a disco | Por decidir en [EST-035](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-035) |
