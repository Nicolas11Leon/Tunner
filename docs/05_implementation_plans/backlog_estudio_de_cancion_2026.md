# Backlog conciliado: Estudio de canción, producción e IA por MCP

## Metadatos del Documento

- **ID del Documento:** `DOC-BACKLOG-2026-001`
- **Título Oficial:** `Backlog conciliado del Estudio de canción`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-27`
- **Última Modificación:** `2026-12-28`
- **Fase Asociada:** `Global`
- **Revisor Principal:** `Nicolás León`
- **Issue maestro:** [#1535](https://github.com/Nicolas11Leon/Tunner/issues/1535)
- **Plan relacionado:** [PLAN-GLOBAL-ESTUDIO-2026-001](plan_estudio_de_cancion_2026.md)
- **Auditoría de base:** [DOC-AUDIT-2026-004](../05_audits/2026-12-27_auditoria_integral_app_mcp_y_flujo.md)

---

## 1. Resumen

Este backlog une en un solo orden los 253 issues que ya estaban abiertos y 90 nuevos.

| Grupo | Cantidad | Qué se hace |
|---|---:|---|
| Historias y fallos ya abiertos | 202 | Se conservan y reciben fase y carril |
| Issues con su PR ya fusionado en `qa` | 11 | Se comprueban en la app y se cierran |
| Épicas y backlogs ya abiertos | 40 | Se conservan como contenedores |
| **Issues nuevos** | **90** | Cubren lo que ningún backlog recogía |
| **Épicas nuevas** | **10** | Agrupan los issues nuevos |

Los issues nuevos cubren el flujo de trabajo, la teoría musical, el Estudio de canción, la producción avanzada y la composición con IA. No repiten los backlogs [#1269](https://github.com/Nicolas11Leon/Tunner/issues/1269) (interfaz) y [#1500](https://github.com/Nicolas11Leon/Tunner/issues/1500) (producción): los citan cuando se apoyan en ellos.

---

## 2. Cómo leerlo

- **Fase:** orden en el que se trabaja, de 0 a 5. Cada fase tiene una puerta de salida descrita en el [plan](plan_estudio_de_cancion_2026.md#6-fases).
- **Carril:** grupo de módulos que avanza en paralelo. Cada carril tiene un issue activo como máximo.
- **Prioridad:** P0 bloquea la puerta de su fase; P1 es necesaria para cerrarla; P2 y P3 pueden pasar a la siguiente si el mantenedor lo aprueba.
- **Tamaño:** S, un cambio localizado; M, un módulo; L, varios módulos o un diseño nuevo.

### Issues por carril y fase

Cada celda suma los issues ya abiertos y los nuevos. No incluye los 11 que solo falta comprobar.

| Carril | Fase 0 | Fase 1 | Fase 2 | Fase 3 | Fase 4 | Fase 5 | Total |
|---|---:|---:|---:|---:|---:|---:|---:|
| Producción | 21 | 14 | 37 | 28 | 5 | 1 | 106 |
| Notación | 3 | 13 | 14 | 9 | 3 | 0 | 42 |
| DJ | 4 | 4 | 3 | 4 | 1 | 0 | 16 |
| Práctica y aprendizaje | 7 | 14 | 20 | 11 | 1 | 0 | 53 |
| Plataforma | 20 | 30 | 17 | 3 | 1 | 4 | 75 |
| **Total** | **55** | **75** | **91** | **55** | **11** | **5** | **292** |

---

## 3. Épicas e issues nuevos

Cada épica incluye sus drivers (lo que obliga a hacerla), sus killers (lo que puede hacerla fracasar) y sus trade-offs (lo que se gana y se pierde). Los documentos y diagramas completos se escriben en la primera etapa de cada épica, con la [plantilla de épica](../templates/plantilla_epica.md).

### EST-E01. Flujo de trabajo confiable

**Fase 0** · [#1536](https://github.com/Nicolas11Leon/Tunner/issues/1536)

Que `qa` esté siempre utilizable y que ningún cambio entre sin pruebas ni documentación.

**Drivers**

- 56 de los últimos 60 PR se fusionaron con alguna comprobación en rojo.
- Solo 1 de los últimos 94 PR de código tocó `docs/`.
- 50 issues se cerraron con todo su código fuera de la app y del MCP.
- El creador exige que cada etapa quede documentada.

**Killers**

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| CI tarda tanto que invita a saltárselo | Un PR espera más de 30 minutos | Repartir las pruebas en más grupos antes de relajar la regla |
| La documentación se vuelve un trámite | Expedientes sin datos propios del issue | La revisión los devuelve; CI solo comprueba la estructura |

**Trade-offs**

| Decisión | Se gana | Se pierde |
|---|---|---|
| Regla sin excepciones en `qa` | La rama siempre se puede usar y publicar | Ya no se fusiona en minutos, ni siquiera en una urgencia |
| Un expediente por issue | El porqué de cada cambio queda escrito | Más tiempo de escritura en cada cambio |

**Documentos de la épica:** Protocolo actualizado, plantillas de épica y expediente, ADR de protección de `qa`.

<a id="est-001"></a>

#### EST-001 · Ejecutar la calidad estática aunque falle un grupo de pruebas

[#1546](https://github.com/Nicolas11Leon/Tunner/issues/1546) · P0 · Fase 0 · Plataforma · Tamaño S · Depende de: nada

**Problema.** El trabajo que revisa análisis, formato, tamaño de archivos y cobertura espera a los cuatro grupos de pruebas (`ci.yml:290-292`). Si uno falla, GitHub lo omite y esos fallos no se ven.

**Hecho cuando:**

- Con una prueba rota a propósito, análisis, formato y tamaño se ejecutan y muestran su resultado.
- La cobertura se calcula cuando pasan los cuatro grupos.

<a id="est-002"></a>

#### EST-002 · Dejar de cancelar las verificaciones de `qa`

[#1547](https://github.com/Nicolas11Leon/Tunner/issues/1547) · P0 · Fase 0 · Plataforma · Tamaño S · Depende de: nada

**Problema.** La cancelación automática también se aplica a `qa` (`ci.yml:20-22`). Entre el 17 y el 21 de diciembre se cancelaron 119 de sus 132 ejecuciones.

**Hecho cuando:**

- Dos fusiones seguidas en `qa` terminan con dos ejecuciones completas.
- En los PR se siguen cancelando las ejecuciones antiguas.

<a id="est-003"></a>

#### EST-003 · Comprobar en CI que cada PR trae su documentación

[#1548](https://github.com/Nicolas11Leon/Tunner/issues/1548) · P0 · Fase 0 · Plataforma · Tamaño M · Depende de: [EST-006](#est-006)

**Problema.** La regla existe, pero nada la comprueba: 1 de los últimos 94 PR de código tocó `docs/`.

**Hecho cuando:**

- Un PR que cambia código sin expediente, o con una sección vacía, queda en rojo y el mensaje dice qué falta.
- El mismo PR pasa a verde al completarlo.
- El comprobador detecta también números repetidos y enlaces rotos, y tiene sus propias pruebas.

<a id="est-004"></a>

#### EST-004 · Comprobar en CI que lo nuevo se usa en la app

[#1549](https://github.com/Nicolas11Leon/Tunner/issues/1549) · P0 · Fase 0 · Plataforma · Tamaño S · Depende de: nada · Relacionado: [#1534](https://github.com/Nicolas11Leon/Tunner/issues/1534)

**Problema.** 107 archivos de `lib/` no se alcanzan ni desde la app ni desde el MCP. 50 issues se cerraron el 18 de diciembre con todo su código en ellos.

**Hecho cuando:**

- Un PR que añade un archivo al que no se llega desde la app ni desde el MCP queda en rojo, y el mensaje lo nombra.
- Los casos actuales quedan en una lista que solo puede reducirse.

<a id="est-005"></a>

#### EST-005 · Proteger `qa`: sin CI en verde no se fusiona

[#1550](https://github.com/Nicolas11Leon/Tunner/issues/1550) · P0 · Fase 0 · Plataforma · Tamaño S · Depende de: [EST-001](#est-001), [EST-002](#est-002), [EST-003](#est-003), [EST-004](#est-004), [EST-089](#est-089) · Relacionado: [#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523), [#1529](https://github.com/Nicolas11Leon/Tunner/issues/1529), [#1530](https://github.com/Nicolas11Leon/Tunner/issues/1530), [#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531)

**Problema.** `qa` no tiene protección: 56 de los últimos 60 PR se fusionaron con alguna comprobación en rojo.

**Hecho cuando:**

- Un PR con una prueba en rojo no se puede fusionar, tampoco con la cuenta del mantenedor.
- Son obligatorias la calidad estática, los cuatro grupos de pruebas, la integración en Linux, la documentación y la comprobación de uso.
- Queda escrito cómo actuar en una urgencia sin desactivar la regla.

<a id="est-006"></a>

#### EST-006 · Actualizar protocolo, plantillas y formularios al ciclo completo

[#1551](https://github.com/Nicolas11Leon/Tunner/issues/1551) · P1 · Fase 0 · Plataforma · Tamaño M · Depende de: nada

**Problema.** El protocolo actual termina en el PR. No pide registrar el análisis, los resultados de las pruebas ni los arreglos posteriores, y no menciona drivers, killers ni trade-offs. Tampoco exige ver la función en la app: 50 issues se cerraron con todo su código fuera de ella.

**Hecho cuando:**

- Las plantillas de épica y de expediente están aprobadas y enlazadas desde `AGENTS.md`.
- GitHub ofrece formularios de épica, historia y fallo con esos campos. Exigen al menos un criterio que se compruebe usando la app.
- Un issue real se completa de principio a fin con ellas, como prueba.

<a id="est-007"></a>

#### EST-007 · Ordenar `docs/`: numeración, estados, carpetas y enlaces

[#1552](https://github.com/Nicolas11Leon/Tunner/issues/1552) · P1 · Fase 0 · Plataforma · Tamaño M · Depende de: nada

**Problema.** Hay 6 números de ADR y 11 de casos de uso repetidos, planes en cuatro carpetas, 66 enlaces rotos y 27 documentos con rutas `file:///` de un equipo concreto. A los índices les faltan 40 ADR y 62 casos de uso.

**Hecho cuando:**

- El comprobador informa de cero números repetidos y cero enlaces rotos.
- Los planes viven en una sola carpeta y los estados usan un único vocabulario.
- Un índice permite encontrar cualquier documento por épica, módulo y estado.

<a id="est-008"></a>

#### EST-008 · Alinear la carta del producto con la visión y la licencia actuales

[#1553](https://github.com/Nicolas11Leon/Tunner/issues/1553) · P1 · Fase 0 · Plataforma · Tamaño S · Depende de: nada

**Problema.** La carta describe una app solo educativa y dice que la licencia es MIT (`product_charter.md:50`). El proyecto se publica con AGPL v3 y su prioridad es la producción musical.

**Hecho cuando:**

- La carta, el README y `AGENTS.md` dicen lo mismo sobre visión, licencia y uso de internet.
- El protocolo recoge la excepción del asistente de IA.

<a id="est-009"></a>

#### EST-009 · Verificar en la app y cerrar los 11 issues ya fusionados

[#1554](https://github.com/Nicolas11Leon/Tunner/issues/1554) · P1 · Fase 0 · Plataforma · Tamaño M · Depende de: nada

**Problema.** Trece issues tienen su PR fusionado en `qa` y siguen abiertos, porque GitHub solo los cierra al llegar a `main`. Dos de ellos no tuvieron efecto y continúan abiertos: el botón Simple/Pro de [#1271](https://github.com/Nicolas11Leon/Tunner/issues/1271) no se conectó, y el arreglo de [#1274](https://github.com/Nicolas11Leon/Tunner/issues/1274) se hizo en una pieza que la app no usa.

**Hecho cuando:**

- Cada issue se cierra con una captura, una grabación o una medición tomada en la app.
- Los que fallen vuelven a la fase 0.
- Una automatización marca el issue al fusionar en `qa`.

<a id="est-089"></a>

#### EST-089 · Que la prueba de acordes no falle cuando CI va cargada

[#1639](https://github.com/Nicolas11Leon/Tunner/issues/1639) · P1 · Fase 0 · Plataforma · Tamaño M · Depende de: nada · Relacionado: [#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523)

**Problema.** `chord_truth_corpus_test.dart` falla en torno a una de cada cien ejecuciones de CI: 4 de 427 entre el 1 y el 21 de diciembre, y otra el día 27. Entrega el acorde una sola vez, en seis bloques, y el detector descarta a propósito los que esperan más de 45 ms (`pitch_detector_service.dart:432-436` y `:580-586`). Con el equipo ocupado se pierden casi todos y el acorde no se reconoce. Con `qa` protegida, cada fallo así bloquearía un PR sin motivo.

Otras tres pruebas fallaron en local con el equipo cargado y pasan cuando corren solas: `us_5_3_media_vault_playback_and_persistence_test.dart:165`, `us_fs_02_fast_polyphonic_song_transcription_test.dart:108` y `a2_us_1_7_heavy_compute_isolate_offload_test.dart:182`.

**Hecho cuando:**

- La prueba de acordes pasa 40 de 40 veces con ocho arranques a la vez, sin subir su plazo ni cambiar el descarte del detector.
- Sigue fallando si el detector reconoce otro acorde.
- Las otras tres dejan de depender de la carga del equipo, sin relajar sus límites.

### EST-E02. Nada miente y nada se pierde

**Fase 0** · [#1537](https://github.com/Nicolas11Leon/Tunner/issues/1537)

Quitar de todos los módulos los datos falsos, los fallos silenciosos y las pérdidas de trabajo.

**Drivers**

- Un estudio que muestra datos inventados pierde la confianza del músico.
- Hay 29 historias ya escritas de este tipo, repartidas entre los cinco carriles.

**Killers**

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| Arreglos que tapan el síntoma | Un issue cerrado se reabre | La prueba debe fallar antes del arreglo y pasar después |

**Trade-offs**

| Decisión | Se gana | Se pierde |
|---|---|---|
| Mostrar «no disponible» en lugar de un valor inventado | Lo que se ve es cierto | Algunas pantallas quedan más vacías hasta completar la función |

**Documentos de la épica:** Contrato de estados y errores visibles, y un caso de uso de error por módulo afectado.

<a id="est-010"></a>

#### EST-010 · Que el afinador escuche cualquier instrumento desde el primer uso

[#1555](https://github.com/Nicolas11Leon/Tunner/issues/1555) · P0 · Fase 0 · Práctica y aprendizaje · Tamaño M · Depende de: nada · Relacionado: [#1362](https://github.com/Nicolas11Leon/Tunner/issues/1362)

**Problema.** El instrumento inicial es la flauta y el detector descarta lo que queda fuera de 261,6 a 2.093 Hz. Con 82,4, 110 y 196,5 Hz, notas propias de una guitarra, la pantalla dice «Esperando audio» (`tuner_vm_context.dart:168`, `instrument_profile_entity.dart:67-68`).

**Hecho cuando:**

- Recién instalada, la app detecta de 27,5 a 4.186 Hz con 1 cent de error máximo en tonos estables.
- El instrumento elegido orienta, pero no silencia.
- La pantalla distingue entre micrófono apagado, sin señal y nota fuera del registro del instrumento.

<a id="est-011"></a>

#### EST-011 · Abrir la app aunque el audio del sistema no responda

[#1556](https://github.com/Nicolas11Leon/Tunner/issues/1556) · P0 · Fase 0 · Plataforma · Tamaño M · Depende de: nada

**Problema.** El motor de audio se inicia en el hilo de la interfaz antes de mostrar la ventana (`tunner_audio_engine.c:289-294`). Con el servidor de audio sin responder, la ventana no apareció en 27 segundos.

**Hecho cuando:**

- Con el audio detenido, la ventana aparece en menos de 2 segundos y avisa de que no hay audio.
- «Reintentar» recupera el sonido sin reiniciar la app.

<a id="est-012"></a>

#### EST-012 · Una sola carpeta para los archivos del usuario

[#1557](https://github.com/Nicolas11Leon/Tunner/issues/1557) · P0 · Fase 0 · Plataforma · Tamaño M · Depende de: nada · Relacionado: [#1315](https://github.com/Nicolas11Leon/Tunner/issues/1315), [#1349](https://github.com/Nicolas11Leon/Tunner/issues/1349)

**Problema.** Las partituras, tomas y presets van a `Documents/TunnerProjects`, una ruta en inglés escrita a mano. Los ajustes, los proyectos del rack y una segunda copia de las pistas exportadas van a la carpeta de documentos del sistema. Si no existe la variable `HOME`, algo habitual en Android, la app crea una carpeta temporal nueva en cada arranque (`local_disk_studio_file_system_repository.dart:86-97`).

**Hecho cuando:**

- En Android, lo guardado sigue ahí después de cerrar y abrir la app.
- En un equipo en español, todo queda en la carpeta de documentos del sistema, sin copias duplicadas.
- Lo que ya existe en la carpeta anterior se sigue viendo, y la app ofrece moverlo sin borrar el original.

<a id="est-013"></a>

#### EST-013 · Que el MCP solo informe de lo que realmente hizo

[#1558](https://github.com/Nicolas11Leon/Tunner/issues/1558) · P0 · Fase 0 · Producción · Tamaño M · Depende de: nada

**Problema.** Varias respuestas afirman cosas que no ocurren: voces y ortografía «válidas» sin comprobarlas (`notation_handlers_measure_ops.dart:436-437`), un canal de batería y un programa de bajo que el MIDI no contiene, y pistas separadas idénticas a la mezcla.

**Hecho cuando:**

- Cada dato de la respuesta sale del archivo generado o de una comprobación real.
- Lo que aún no se hace aparece como «no disponible».
- Un parámetro sin efecto, como `instrumentMap`, devuelve un error claro.

<a id="est-014"></a>

#### EST-014 · Dejar de inventar pistas al exportar

[#1559](https://github.com/Nicolas11Leon/Tunner/issues/1559) · P0 · Fase 0 · Producción · Tamaño S · Depende de: nada · Relacionado: [#1351](https://github.com/Nicolas11Leon/Tunner/issues/1351), [#1520](https://github.com/Nicolas11Leon/Tunner/issues/1520)

**Problema.** La app no mira qué notas tiene cada pista. A la segunda le pone un acorde mayor sobre la primera nota de cada compás, y desde la tercera repite la melodía (`stem_export_orchestration_operations.dart:124-146`). En el Canon en Re Mayor, el bajo suena en Fa# mayor y Si mayor, dos acordes ajenos a la tonalidad. La mezcla incluye esas pistas.

**Hecho cuando:**

- El archivo de cada pista contiene sus notas y ninguna más.
- Una pista sin notas no se exporta, y la app lo explica.
- Una prueba compara las notas del audio exportado con las de la partitura.

<a id="est-015"></a>

#### EST-015 · Mostrar el nivel real en el medidor maestro

[#1560](https://github.com/Nicolas11Leon/Tunner/issues/1560) · P1 · Fase 0 · Producción · Tamaño S · Depende de: nada · Relacionado: [#1332](https://github.com/Nicolas11Leon/Tunner/issues/1332)

**Problema.** El indicador «MTR» de la barra inferior imprime la ganancia configurada y no el nivel: marca 0,0 dB en silencio (`studio_master_meter_mini_pill_widget.dart:160`).

**Hecho cuando:**

- En silencio no marca nivel y con un tono de −12 dBFS marca −12 dB, con ±0,5 dB de error.

<a id="est-016"></a>

#### EST-016 · Mostrar nota e instrumento reales en el rack

[#1561](https://github.com/Nicolas11Leon/Tunner/issues/1561) · P1 · Fase 0 · Producción · Tamaño S · Depende de: nada

**Problema.** Con la flauta seleccionada, el rack muestra «Guitarra Clásica» y una nota activa E2 sin ninguna señal.

**Hecho cuando:**

- Sin señal no aparece ninguna nota.
- El instrumento coincide con el seleccionado en el resto de la app.

<a id="est-017"></a>

#### EST-017 · Dejar de ocultar errores

[#1562](https://github.com/Nicolas11Leon/Tunner/issues/1562) · P1 · Fase 0 · Plataforma · Tamaño M · Depende de: nada

**Problema.** 36 bloques `catch` de `lib/` descartan el error sin registrarlo ni avisar. Ya existe un centro de avisos con historial, sin conectar (`studio_notification_center.dart`).

**Hecho cuando:**

- Cada error se registra, y los que afectan al usuario se muestran con una acción posible.
- Una prueba de arquitectura impide añadir bloques vacíos.

<a id="est-018"></a>

#### EST-018 · Recorrer en la app los módulos que la auditoría no probó

[#1563](https://github.com/Nicolas11Leon/Tunner/issues/1563) · P1 · Fase 0 · Plataforma · Tamaño L · Depende de: nada

**Problema.** 16 módulos no se usaron en vivo durante la auditoría; sus issues vienen de revisar el código.

**Hecho cuando:**

- Cada módulo tiene una prueba de uso real documentada, con audio cuando corresponda.
- Los fallos nuevos entran en el backlog con su fase.

<a id="est-019"></a>

#### EST-019 · Mostrar la versión instalada

[#1564](https://github.com/Nicolas11Leon/Tunner/issues/1564) · P2 · Fase 0 · Plataforma · Tamaño S · Depende de: nada

**Problema.** La barra superior muestra siempre «v1.0.0» (`studio_desktop_app_shell.dart:61`), aunque el paquete declara la 1.1.1.

**Hecho cuando:**

- La versión sale del paquete compilado en todos los lugares donde aparece.

<a id="est-088"></a>

#### EST-088 · Que el tempo y los efectos se oigan en los platos DJ

[#1638](https://github.com/Nicolas11Leon/Tunner/issues/1638) · P1 · Fase 0 · DJ · Tamaño M · Depende de: nada · Relacionado: [#651](https://github.com/Nicolas11Leon/Tunner/issues/651), [#1504](https://github.com/Nicolas11Leon/Tunner/issues/1504), [#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523)

**Problema.** Los mandos de tempo, sincronización, bloqueo de tono, delay y Beat FX se mueven, pero el sonido no cambia. El motor solo crea esos efectos para las cuatro primeras pistas (`tunner_audio_engine.c:143`), y los platos usan la 7 y la 8 (`dj_deck_audio_service.dart:39-40`) desde el [PR 609](https://github.com/Nicolas11Leon/Tunner/pull/609), del 7 de diciembre. Allí las órdenes se descartan sin error. El ecualizador y el filtro sí funcionan.

Ampliar el límite no basta. En las pistas que sí tienen los efectos, cambiar el tempo acaba cortando el sonido: sin bloqueo de tono queda en silencio en 0,7 segundos, y con él hay cortes desde 1,6 segundos (medido con bloques de 256 muestras). En cada bloque el motor pide 32 o 64 muestras más de las que usa (`tunner_audio_engine_mix.c:277` y `:308`), y el sobrante se acumula hasta desbordar el búfer. Además, con el bloqueo de tono activado nunca se aplica el cambio de tonalidad.

**Hecho cuando:**

- En los dos platos, el tempo, la sincronización, el bloqueo de tono, el cambio de tonalidad, el delay y cada Beat FX cambian el sonido, medido en las pistas que usa la consola.
- Una canción de cinco minutos suena entera, sin silencios ni cortes, con tempos de 0,5 a 2 y con el bloqueo de tono activado o no.
- Las pruebas nuevas fallan con el código actual y pasan con el arreglo.
- Una persona mezcla en la app dos canciones de distinto tempo y lo confirma de oído.

<a id="est-090"></a>

#### EST-090 · Dar el registrador de la sesión al resto de servicios

[#1640](https://github.com/Nicolas11Leon/Tunner/issues/1640) · P2 · Fase 0 · Plataforma · Tamaño M · Depende de: nada · Relacionado: [#1506](https://github.com/Nicolas11Leon/Tunner/issues/1506), [#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531)

**Problema.** El ADR 0292 (`0292_explicit_logger_composition_roots.md`) pide que todos los servicios anoten sus avisos en el registrador de su sesión. [#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531) lo corrige en la entrada y la salida de audio; faltan los demás:

- El sintetizador, el detector de altura y la grabadora de prácticas nombran el registrador global en 18 sitios y no aceptan otro.
- El guardado de ajustes y el de la consola DJ usan el global, porque la composición no les da ninguno (`studio_composition_root.dart:367`, `:401`, `:415` y `:419`).
- Se pierden los avisos del acceso a archivos, del importador (`:238` y `:370`) y del puente de audio del servidor MCP (`headless_composition_root.dart:161`).

Quien busca la causa de un fallo no encuentra esos avisos en el registro de su sesión.

**Hecho cuando:**

- En `lib/`, `StudioDebugLogger.instance` solo aparece en su propio archivo y en `main.dart`.
- La comprobación de arquitectura ARCH-07 lo exige en todo `lib/`, sin lista de excepciones.
- Con dos sesiones abiertas a la vez, cada aviso llega solo a la suya.

### EST-E03. Núcleo musical único

**Fase 1** · [#1538](https://github.com/Nicolas11Leon/Tunner/issues/1538)

Una sola implementación de tiempo, acordes, armonía y exportación para la app y para la IA.

**Drivers**

- El lector de cifrados acierta 3 de 27 acordes.
- Conviven dos unidades de tiempo con el mismo nombre.
- La IA solo puede componer con fundamento si la teoría que usa es correcta.

**Killers**

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| El cambio de unidad de tiempo rompe proyectos guardados | Un proyecto antiguo no suena o no se ve igual | Migrador con copia previa; el lector antiguo se conserva |
| El validador molesta más de lo que ayuda | Más del 5 % de avisos falsos en obras correctas | La regla pasa de error a sugerencia hasta afinarla |

**Trade-offs**

| Decisión | Se gana | Se pierde |
|---|---|---|
| Reescribir el lector de acordes en vez de parchearlo | Una gramática completa y comprobable | Más trabajo inicial que corregir casos sueltos |
| Eliminar la unidad de tiempo antigua | Desaparece una clase entera de errores | Hay que revisar 75 usos y migrar proyectos |

**Documentos de la épica:** Documento técnico de tiempo y acordes, ADR de unidad única, ADR del paquete de teoría.

<a id="est-020"></a>

#### EST-020 · Canciones de referencia para probar el contenido musical

[#1565](https://github.com/Nicolas11Leon/Tunner/issues/1565) · P0 · Fase 1 · Notación · Tamaño M · Depende de: nada

**Problema.** Ya hay 30 obras de referencia para convertir partituras (`test/golden_notation`), todas de un solo instrumento. Ninguna prueba compara con el resultado musical esperado las pistas exportadas, los ritmos generados ni todas las notas de un cifrado.

**Hecho cuando:**

- A las 30 se suman diez obras de dominio público con varios instrumentos, cifrados, compases y estilos variados.
- Cada exportación y cada herramienta musical se compara con ellas en CI.

<a id="est-021"></a>

#### EST-021 · Una sola unidad de tiempo en todo el código

[#1566](https://github.com/Nicolas11Leon/Tunner/issues/1566) · P0 · Fase 1 · Notación · Tamaño L · Depende de: [EST-020](#est-020)

**Problema.** Conviven dos clases `TimeSignature`. Para un compás de 4/4, `totalTicks` vale 16 en una (`score_tree.dart:67`) y 3.840 en la otra (`time_signature.dart:216`). Hay 75 usos ambiguos.

**Hecho cuando:**

- Solo existe la rejilla de 960 ticks por negra.
- Los proyectos guardados con la rejilla antigua se abren igual, con copia previa.
- Una prueba de arquitectura impide volver a la antigua.

<a id="est-022"></a>

#### EST-022 · Reescribir el lector de cifrados de acordes

[#1567](https://github.com/Nicolas11Leon/Tunner/issues/1567) · P0 · Fase 1 · Notación · Tamaño M · Depende de: nada

**Problema.** Acierta 3 de 27 cifrados habituales. Convierte a minúsculas antes de distinguir `M7` de `m7`, omite terceras y quintas, y rechaza C6, C9, Cdim, Caug y Csus2 (`chord_symbol.dart:79-122`).

**Hecho cuando:**

- Un corpus de al menos 150 cifrados, con sus notas esperadas, pasa completo.
- Leer y volver a escribir un cifrado conserva el acorde.
- Un cifrado inválido se rechaza con un mensaje útil.

<a id="est-023"></a>

#### EST-023 · Bajo y batería que ocupen el compás completo

[#1568](https://github.com/Nicolas11Leon/Tunner/issues/1568) · P0 · Fase 1 · Producción · Tamaño S · Depende de: [EST-021](#est-021), [EST-022](#est-022)

**Problema.** El generador usa la unidad antigua y comprime cada compás en 16 de sus 3.840 ticks (`groove_generator_engine.dart:140` y `:246`).

**Hecho cuando:**

- En 4/4, 3/4 y 6/8 las notas se reparten por todo el compás, en las posiciones del estilo.
- La prueba compara posiciones, no solo la ausencia de errores.

<a id="est-024"></a>

#### EST-024 · Comprobar de verdad voces, ortografía y tesitura

[#1569](https://github.com/Nicolas11Leon/Tunner/issues/1569) · P0 · Fase 1 · Notación · Tamaño L · Depende de: [EST-021](#est-021), [EST-022](#est-022), [EST-020](#est-020)

**Problema.** El validador devuelve como resultado la opción que recibió. Dos voces en quintas y octavas paralelas salen «válidas».

**Hecho cuando:**

- Veinte casos con errores conocidos, como quintas y octavas paralelas, se detectan todos.
- En las obras de referencia correctas, menos del 5 % de los avisos son falsos.
- Cada aviso indica compás, voces y regla.

<a id="est-025"></a>

#### EST-025 · Un solo paquete de teoría musical

[#1570](https://github.com/Nicolas11Leon/Tunner/issues/1570) · P1 · Fase 1 · Notación · Tamaño M · Depende de: [EST-021](#est-021), [EST-022](#est-022)

**Problema.** 26 archivos de teoría están duplicados entre `packages/tunner_core` y `lib/core/domain/theory`, y 3 ya son distintos.

**Hecho cuando:**

- La app y el MCP importan el mismo paquete.
- Una prueba impide duplicarlo de nuevo.

<a id="est-026"></a>

#### EST-026 · Análisis armónico con grados y funciones

[#1571](https://github.com/Nicolas11Leon/Tunner/issues/1571) · P1 · Fase 1 · Notación · Tamaño M · Depende de: [EST-022](#est-022)

**Problema.** La herramienta `roman_analysis` devuelve listas de notas, sin números romanos.

**Hecho cuando:**

- Identifica grados, inversiones y dominantes secundarias en 20 progresiones de referencia, mayores y menores.

<a id="est-027"></a>

#### EST-027 · MIDI con instrumentos, canales y nombres correctos

[#1572](https://github.com/Nicolas11Leon/Tunner/issues/1572) · P1 · Fase 1 · Notación · Tamaño M · Depende de: [EST-021](#est-021), [EST-020](#est-020)

**Problema.** Por MCP, todas las pistas salen con el programa 0, y `tunner_render` no pone la batería en el canal 10. Desde la app solo se exporta la melodía. El exportador de canción completa sí asigna instrumentos y canales, pero la app no lo usa (`canonical_midi_exporter_full_song.dart`).

**Hecho cuando:**

- Un lector MIDI independiente ve el instrumento, el nombre y el canal de cada pista.
- La batería suena como batería al abrir el archivo en otro programa.

<a id="est-028"></a>

#### EST-028 · MusicXML con una parte por instrumento

[#1573](https://github.com/Nicolas11Leon/Tunner/issues/1573) · P1 · Fase 1 · Notación · Tamaño M · Depende de: [EST-021](#est-021), [EST-020](#est-020)

**Problema.** Por MCP, seis instrumentos salen como una sola parte de seis pentagramas, con claves erróneas, sin acordes y sin compositor. Desde la app solo sale la melodía, en una parte que se llama como la obra.

**Hecho cuando:**

- El archivo cumple el esquema XSD oficial.
- MuseScore lo abre con las mismas partes, claves, acordes y autoría.
- Importarlo de nuevo conserva todas las notas.

<a id="est-029"></a>

#### EST-029 · PDF y ABC legibles y con autoría

[#1574](https://github.com/Nicolas11Leon/Tunner/issues/1574) · P1 · Fase 1 · Notación · Tamaño M · Depende de: [EST-020](#est-020)

**Problema.** Por MCP, el PDF reúne seis pentagramas en uno solo, ilegible, y tanto el PDF como el ABC pierden el título y el compositor. Desde la app, al PDF le falta la armadura y solo lleva la melodía.

**Hecho cuando:**

- El PDF muestra un pentagrama por parte, con título, autor, claves, armadura y acordes.
- El ABC se vuelve a importar con las mismas notas.

### EST-E04. Interfaz común

**Fase 1** · [#1539](https://github.com/Nicolas11Leon/Tunner/issues/1539)

Que los 33 módulos se vean, se lean y se comporten como un solo programa, en español e inglés.

**Drivers**

- Las pantallas mezclan idiomas, y el catálogo de traducción existente no está conectado.
- Hay textos de 10 píxeles o menos e iconos que casi no se ven.
- El modo Simple solo funciona en el afinador.

**Killers**

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| Rediseñar pantallas que el Estudio de canción va a sustituir | Un cambio visual grande en una pantalla marcada «se integra en el estudio» | En esas pantallas solo se corrigen fallos |
| Textos que no caben al traducir | Un desborde a 390 píxeles en cualquiera de los dos idiomas | Las pruebas visuales cubren ambos idiomas |

**Trade-offs**

| Decisión | Se gana | Se pierde |
|---|---|---|
| Componentes comunes antes que pantallas nuevas | Cada mejora llega a todos los módulos | El cambio visible tarda más en aparecer |
| Dos idiomas desde ahora | Alcance mundial sin rehacer pantallas | Cada texto nuevo se escribe dos veces |

**Documentos de la épica:** ADR de traducción, guía de interfaz con glosario, caso de uso del modo Simple y Pro.

<a id="est-030"></a>

#### EST-030 · Sistema de traducción español e inglés

[#1575](https://github.com/Nicolas11Leon/Tunner/issues/1575) · P0 · Fase 1 · Plataforma · Tamaño M · Depende de: nada

**Problema.** Una misma pantalla mezcla los dos idiomas. El issue [#795](https://github.com/Nicolas11Leon/Tunner/issues/795) se cerró con un catálogo de ocho textos que nadie usa (`studio_localization_catalog.dart`).

**Hecho cuando:**

- Cambiar de idioma actualiza la app sin reiniciarla.
- Un glosario fija los términos musicales en los dos idiomas.
- CI rechaza textos escritos directamente en las pantallas ya migradas.

<a id="est-031"></a>

#### EST-031 · Textos legibles: tamaño mínimo y contraste

[#1576](https://github.com/Nicolas11Leon/Tunner/issues/1576) · P1 · Fase 1 · Plataforma · Tamaño M · Depende de: nada · Relacionado: [#1274](https://github.com/Nicolas11Leon/Tunner/issues/1274)

**Problema.** Hay 525 tamaños de letra de 10 píxeles o menos, y textos grises difíciles de leer sobre negro. El arreglo de [#1274](https://github.com/Nicolas11Leon/Tunner/issues/1274) no tuvo efecto, porque se hizo en una pieza que la app no usa.

**Hecho cuando:**

- Ningún texto baja de 12 píxeles.
- Todo el texto cumple el contraste AA de WCAG (4,5:1) en todos los temas.

<a id="est-032"></a>

#### EST-032 · Un solo juego de iconos legibles

[#1577](https://github.com/Nicolas11Leon/Tunner/issues/1577) · P1 · Fase 1 · Plataforma · Tamaño M · Depende de: nada · Relacionado: [#1272](https://github.com/Nicolas11Leon/Tunner/issues/1272), [#1530](https://github.com/Nicolas11Leon/Tunner/issues/1530)

**Problema.** Muchos iconos son imágenes oscuras sobre fondo negro y casi no se ven.

**Hecho cuando:**

- Los iconos son vectoriales y toman el color del tema.
- Cada acción tiene un único icono en toda la app.
- Se distinguen a 1440 y a 390 píxeles de ancho, en temas claros y oscuros.

<a id="est-033"></a>

#### EST-033 · Un solo patrón de paneles y diálogos

[#1578](https://github.com/Nicolas11Leon/Tunner/issues/1578) · P1 · Fase 1 · Plataforma · Tamaño M · Depende de: nada

**Problema.** Hay 52 archivos de ventanas modales y al menos tres estilos distintos.

**Hecho cuando:**

- Un solo componente decide forma, cierre, foco y tamaño en escritorio y móvil.
- Se cierra siempre con Escape, el fondo o el botón, sin perder cambios.

<a id="est-034"></a>

#### EST-034 · Modo Simple y Pro en toda la app

[#1579](https://github.com/Nicolas11Leon/Tunner/issues/1579) · P1 · Fase 1 · Plataforma · Tamaño M · Depende de: [EST-033](#est-033) · Relacionado: [#1271](https://github.com/Nicolas11Leon/Tunner/issues/1271)

**Problema.** Solo el afinador reacciona al modo, y solo desde él se puede cambiar. El botón general existe, pero ninguna pantalla lo usa.

**Hecho cuando:**

- El cambio está en la barra principal y se recuerda.
- Los 33 módulos muestran su versión Simple por defecto.
- Ninguna función desaparece: todas se alcanzan desde el modo Pro.

<a id="est-035"></a>

#### EST-035 · Decidir qué se conecta de las 70 piezas sin uso

[#1580](https://github.com/Nicolas11Leon/Tunner/issues/1580) · P1 · Fase 1 · Plataforma · Tamaño M · Depende de: nada · Relacionado: [#1534](https://github.com/Nicolas11Leon/Tunner/issues/1534)

**Problema.** 30 piezas de interfaz y 40 de motor están escritas y la app no las usa. Los issues abiertos solo nombran 36. Los anexos A y B de la [auditoría](../05_audits/2026-12-27_auditoria_integral_app_mcp_y_flujo.md) indican dónde puede encajar cada una.

**Hecho cuando:**

- Cada pieza tiene una decisión escrita: el issue que la conecta, o el motivo para retirarla. Antes se comprueba si la app ya ofrece algo equivalente.
- Las que se conectan se prueban en la app y, si producen sonido, se escuchan.
- Las que se retiran se borran junto con sus pruebas.

<a id="est-036"></a>

#### EST-036 · Pruebas visuales de las pantallas principales

[#1581](https://github.com/Nicolas11Leon/Tunner/issues/1581) · P1 · Fase 1 · Plataforma · Tamaño M · Depende de: [EST-030](#est-030)

**Problema.** Ninguna prueba compara imágenes de las pantallas: los solapes, los textos cortados y los iconos invisibles llegan a `qa` sin aviso.

**Hecho cuando:**

- Cada pantalla principal se compara a 1440 y 390 píxeles, en los dos idiomas y en un tema claro y otro oscuro.
- Un desborde o un texto cortado pone CI en rojo.

<a id="est-037"></a>

#### EST-037 · Accesibilidad básica: lector de pantalla, teclado y foco

[#1582](https://github.com/Nicolas11Leon/Tunner/issues/1582) · P1 · Fase 1 · Plataforma · Tamaño M · Depende de: nada

**Problema.** 90 de los 215 botones de icono no tienen texto de ayuda ni descripción para lectores de pantalla.

**Hecho cuando:**

- Las acciones principales de cada módulo se usan con teclado y tienen nombre para el lector de pantalla.
- El foco siempre se ve.

<a id="est-038"></a>

#### EST-038 · Pase de interfaz: módulos de producción

[#1583](https://github.com/Nicolas11Leon/Tunner/issues/1583) · P1 · Fase 1 · Producción · Tamaño L · Depende de: [EST-030](#est-030), [EST-032](#est-032), [EST-033](#est-033), [EST-034](#est-034)

**Problema.** Los módulos de este carril mezclan idiomas, tamaños y estilos.

**Hecho cuando:**

- Cada módulo usa la traducción, los iconos, los paneles y el modo Simple comunes.
- No quedan textos en jerga interna.
- Una persona completa la tarea principal de cada módulo sin ayuda.

<a id="est-039"></a>

#### EST-039 · Pase de interfaz: módulos de notación

[#1584](https://github.com/Nicolas11Leon/Tunner/issues/1584) · P1 · Fase 1 · Notación · Tamaño L · Depende de: [EST-030](#est-030), [EST-032](#est-032), [EST-033](#est-033), [EST-034](#est-034)

**Problema.** Los módulos de este carril mezclan idiomas, tamaños y estilos.

**Hecho cuando:**

- Cada módulo usa la traducción, los iconos, los paneles y el modo Simple comunes.
- No quedan textos en jerga interna.
- Una persona completa la tarea principal de cada módulo sin ayuda.

<a id="est-040"></a>

#### EST-040 · Pase de interfaz: consola DJ

[#1585](https://github.com/Nicolas11Leon/Tunner/issues/1585) · P1 · Fase 1 · DJ · Tamaño M · Depende de: [EST-030](#est-030), [EST-032](#est-032), [EST-033](#est-033), [EST-034](#est-034) · Relacionado: [#1398](https://github.com/Nicolas11Leon/Tunner/issues/1398)

**Problema.** La consola muestra demasiados controles a la vez y la forma de onda vacía no explica qué hacer.

**Hecho cuando:**

- La consola usa la traducción, los iconos, los paneles y el modo Simple comunes.
- El modo Simple permite cargar dos canciones y mezclarlas sin ayuda.

<a id="est-041"></a>

#### EST-041 · Pase de interfaz: práctica y aprendizaje

[#1586](https://github.com/Nicolas11Leon/Tunner/issues/1586) · P1 · Fase 1 · Práctica y aprendizaje · Tamaño L · Depende de: [EST-030](#est-030), [EST-032](#est-032), [EST-033](#est-033), [EST-034](#est-034)

**Problema.** Hay botones de micrófono duplicados y nombres internos a la vista, como `constructiveBiomechanical`.

**Hecho cuando:**

- Cada módulo usa la traducción, los iconos, los paneles y el modo Simple comunes.
- No quedan nombres internos ni botones duplicados.
- Una persona completa la tarea principal de cada módulo sin ayuda.

<a id="est-042"></a>

#### EST-042 · Pase de interfaz: inicio, navegación y ajustes

[#1587](https://github.com/Nicolas11Leon/Tunner/issues/1587) · P1 · Fase 1 · Plataforma · Tamaño M · Depende de: [EST-030](#est-030), [EST-032](#est-032), [EST-033](#est-033), [EST-034](#est-034) · Relacionado: [#1279](https://github.com/Nicolas11Leon/Tunner/issues/1279), [#1281](https://github.com/Nicolas11Leon/Tunner/issues/1281)

**Problema.** Un usuario nuevo ve la consola de comandos, tres formas de navegar y datos técnicos antes que una acción clara.

**Hecho cuando:**

- El inicio ofrece primero qué hacer y no datos técnicos.
- Hay una sola forma principal de navegar.
- La búsqueda con Ctrl+K funciona en todas las pantallas, también en la Bóveda.

<a id="est-043"></a>

#### EST-043 · Retirar marcas ajenas de textos y temas

[#1588](https://github.com/Nicolas11Leon/Tunner/issues/1588) · P2 · Fase 1 · Plataforma · Tamaño S · Depende de: nada

**Problema.** La interfaz usa nombres de otros productos, como «Logic Pro Macro Rack», «Flujo Dorico» o «Neve 88RS».

**Hecho cuando:**

- Los temas y paneles usan nombres propios.
- Solo se nombra otra marca para indicar compatibilidad, como un controlador DJ.

### EST-E05. Estudio de canción

**Fase 2** · [#1540](https://github.com/Nicolas11Leon/Tunner/issues/1540)

Crear, escribir, organizar y guardar una canción completa en una sola ventana.

**Drivers**

- La producción musical es la prioridad del proyecto.
- Hoy no hay ningún lugar donde viva la canción.
- La música se guarda en al menos cinco modelos, y los dos formatos de proyecto no se entienden entre sí.

**Killers**

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| El modelo único intenta cubrirlo todo y no se termina | Incluye campos que el caso de uso UC-873 no necesita | Se limita a ese caso; el resto llega con su propia épica |
| El piano roll va lento con canciones largas | Menos de 60 imágenes por segundo con 5.000 notas | Optimizar el dibujo antes de añadir funciones |

**Trade-offs**

| Decisión | Se gana | Se pierde |
|---|---|---|
| Modelo nuevo con adaptadores | Los módulos actuales siguen funcionando durante la transición | Durante la fase 2 conviven el modelo nuevo y los antiguos |
| Una ventana central en vez de pestañas | La canción está siempre a la vista | Hay que reubicar módulos y reaprender la navegación |

**Documentos de la épica:** UC-873, ADR del modelo de canción, ADR del formato `.tunner`, guía de la ventana en escritorio y móvil.

<a id="est-044"></a>

#### EST-044 · Modelo único de canción y un solo formato `.tunner`

[#1589](https://github.com/Nicolas11Leon/Tunner/issues/1589) · P0 · Fase 2 · Producción · Tamaño L · Depende de: [EST-021](#est-021), [EST-025](#est-025) · Relacionado: [#1508](https://github.com/Nicolas11Leon/Tunner/issues/1508), [#1509](https://github.com/Nicolas11Leon/Tunner/issues/1509)

**Problema.** La música se guarda en al menos cinco modelos (`FullSongScore`, `HierarchicalScore`, `SongPackage`, `TimelineProjectEntity` y `MultiTrackSessionEntity`), y los dos formatos `.tunner` en uso no se entienden entre sí ([#1508](https://github.com/Nicolas11Leon/Tunner/issues/1508)). Un migrador que actualiza ambos, con copia de seguridad, está escrito y sin conectar (`tunner_project_file_migrator.dart`).

**Hecho cuando:**

- Un proyecto contiene pistas sin número fijo, clips, secciones, acordes, tempo y mezcla.
- Los formatos actuales se abren y se convierten, con copia previa.
- Guardar, cerrar y abrir devuelve exactamente el mismo proyecto.

<a id="est-045"></a>

#### EST-045 · Ventana del Estudio de canción

[#1590](https://github.com/Nicolas11Leon/Tunner/issues/1590) · P0 · Fase 2 · Producción · Tamaño L · Depende de: [EST-044](#est-044), [EST-030](#est-030), [EST-033](#est-033) · Relacionado: [#1278](https://github.com/Nicolas11Leon/Tunner/issues/1278), [#1293](https://github.com/Nicolas11Leon/Tunner/issues/1293), [#1296](https://github.com/Nicolas11Leon/Tunner/issues/1296)

**Problema.** No hay un lugar central para la canción: pestañas, barra lateral, tarjetas y consola compiten entre sí.

**Hecho cuando:**

- Transporte, pistas, línea de tiempo y editor conviven en una ventana, sin modales para el trabajo principal.
- A 390 píxeles se trabaja por pasos: pistas, editor y mezcla.
- Una persona que no conoce Tunner crea su primera pista sin ayuda.

<a id="est-046"></a>

#### EST-046 · Piano roll

[#1591](https://github.com/Nicolas11Leon/Tunner/issues/1591) · P0 · Fase 2 · Producción · Tamaño L · Depende de: [EST-044](#est-044), [EST-045](#est-045)

**Problema.** No existe un editor de piano roll; solo un icono con ese nombre.

**Hecho cuando:**

- Se pueden crear, mover, alargar, borrar, copiar y cuantizar notas, y cambiar su intensidad, con ratón, teclado y pantalla táctil.
- Con 5.000 notas se mantiene a 60 imágenes por segundo.
- Cada acción se puede deshacer.

<a id="est-047"></a>

#### EST-047 · Partitura completa y piano roll sobre las mismas notas

[#1592](https://github.com/Nicolas11Leon/Tunner/issues/1592) · P0 · Fase 2 · Notación · Tamaño L · Depende de: [EST-044](#est-044), [EST-046](#est-046) · Relacionado: [#1416](https://github.com/Nicolas11Leon/Tunner/issues/1416), [#1417](https://github.com/Nicolas11Leon/Tunner/issues/1417)

**Problema.** La partitura muestra un solo compás, la clave se superpone a la indicación de compás y no aparece la armadura.

**Hecho cuando:**

- Se ve la obra completa, con sus pentagramas, clave, armadura y compás bien separados.
- Un cambio en la partitura aparece en el piano roll, y al revés, sin perder datos.

<a id="est-048"></a>

#### EST-048 · Un solo transporte para toda la canción

[#1593](https://github.com/Nicolas11Leon/Tunner/issues/1593) · P0 · Fase 2 · Producción · Tamaño L · Depende de: [EST-080](#est-080), [EST-044](#est-044) · Relacionado: [#1419](https://github.com/Nicolas11Leon/Tunner/issues/1419), [#1513](https://github.com/Nicolas11Leon/Tunner/issues/1513), [#1527](https://github.com/Nicolas11Leon/Tunner/issues/1527)

**Problema.** La reproducción de la partitura depende del módulo del afinador, y cada zona tiene su propio control de reproducción. El paso de la partitura al secuenciador exacto está escrito y sin conectar (`score_sequencer_adapter.dart`).

**Hecho cuando:**

- Reproducir, pausar, repetir un tramo y contar antes de empezar funcionan igual en todo el estudio.
- El cabezal coincide con lo que suena, con 10 ms de diferencia máxima.

<a id="est-049"></a>

#### EST-049 · Crear una canción desde cero o desde plantilla

[#1594](https://github.com/Nicolas11Leon/Tunner/issues/1594) · P1 · Fase 2 · Producción · Tamaño M · Depende de: [EST-044](#est-044), [EST-045](#est-045) · Relacionado: [#1278](https://github.com/Nicolas11Leon/Tunner/issues/1278)

**Problema.** Solo se puede crear una partitura en blanco, con título, compás y tempo. Nada permite crear una canción con sus pistas e instrumentos.

**Hecho cuando:**

- «Nueva canción» lleva a un proyecto listo para tocar en tres pasos o menos.
- Hay plantillas para banda, piano y voz, electrónica y proyecto vacío.
- Los proyectos recientes se abren desde el inicio.

<a id="est-050"></a>

#### EST-050 · Secciones y pista de acordes

[#1595](https://github.com/Nicolas11Leon/Tunner/issues/1595) · P1 · Fase 2 · Producción · Tamaño M · Depende de: [EST-044](#est-044), [EST-022](#est-022)

**Problema.** No hay forma de ver ni mover la estructura de la canción.

**Hecho cuando:**

- Se pueden marcar estrofa, estribillo y puente, y moverlos con todas sus pistas.
- Al cambiar un acorde, el estudio propone ajustar las notas, pero no las toca sin permiso.

<a id="est-051"></a>

#### EST-051 · Deshacer, autoguardado y recuperación del proyecto

[#1596](https://github.com/Nicolas11Leon/Tunner/issues/1596) · P0 · Fase 2 · Producción · Tamaño M · Depende de: [EST-044](#est-044) · Relacionado: [#1412](https://github.com/Nicolas11Leon/Tunner/issues/1412), [#1510](https://github.com/Nicolas11Leon/Tunner/issues/1510)

**Problema.** No hay un historial común del proyecto: la línea de tiempo no permite deshacer ([#1412](https://github.com/Nicolas11Leon/Tunner/issues/1412)) y la recuperación tras un cierre está sin comprobar ([#1510](https://github.com/Nicolas11Leon/Tunner/issues/1510)).

**Hecho cuando:**

- Deshacer funciona igual en pistas, notas y mezcla.
- Tras un cierre forzado se recupera todo, salvo los últimos 10 segundos como máximo.

<a id="est-052"></a>

#### EST-052 · Canciones de ejemplo completas

[#1597](https://github.com/Nicolas11Leon/Tunner/issues/1597) · P1 · Fase 2 · Notación · Tamaño M · Depende de: [EST-044](#est-044)

**Problema.** El Canon de ejemplo tiene 2 compases y 8 notas de melodía, y sus pistas de bajo y armonía están vacías (`song_decomposer_service.dart:79-162`).

**Hecho cuando:**

- Hay cinco canciones completas, propias o de dominio público, con todas sus pistas.
- Cada una enseña una función del estudio.

<a id="est-053"></a>

#### EST-053 · Prueba de cierre: producir una canción completa

[#1598](https://github.com/Nicolas11Leon/Tunner/issues/1598) · P0 · Fase 2 · Producción · Tamaño M · Depende de: [EST-045](#est-045), [EST-046](#est-046), [EST-047](#est-047), [EST-048](#est-048), [EST-051](#est-051), [EST-054](#est-054), [EST-055](#est-055), [EST-056](#est-056), [EST-057](#est-057)

**Problema.** El primer hito se cierra con una canción real, no con una lista de funciones.

**Hecho cuando:**

- El caso de uso UC-873 se completa de principio a fin, sin ayuda y sin fallos.
- Los archivos exportados se abren en otros dos programas con las mismas pistas.
- La grabación del proceso queda en el expediente.

### EST-E06. Sonido, mezcla y exportación

**Fase 2** · [#1541](https://github.com/Nicolas11Leon/Tunner/issues/1541)

Que lo que se escucha sea bueno y que lo que se exporta sea exactamente eso.

**Drivers**

- Todo suena con un único banco de 6 MB.
- Ni la app ni el MCP exportan las pistas reales de la canción.
- La licencia del banco actual hay que revisarla frente a AGPL v3.

**Killers**

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| El banco bueno pesa demasiado para el móvil | El instalador supera 200 MB | Incluir un banco base y ofrecer los demás como descarga opcional |
| Lo exportado no suena como lo escuchado | Una diferencia mayor de −60 dBFS en la canción de referencia | No se cierra la fase hasta igualarlos |

**Trade-offs**

| Decisión | Se gana | Se pierde |
|---|---|---|
| Un solo grafo para escuchar y exportar | Mismo sonido en todas partes | Hay que retirar varios sintetizadores que hoy funcionan por su cuenta |

**Documentos de la épica:** ADR del grafo de audio, ADR del banco de sonidos, documento técnico de volumen y exportación.

<a id="est-054"></a>

#### EST-054 · Un solo grafo de audio para escuchar y exportar

[#1599](https://github.com/Nicolas11Leon/Tunner/issues/1599) · P0 · Fase 2 · Producción · Tamaño L · Depende de: [EST-044](#est-044)

**Problema.** Hay varios sintetizadores y renderizadores separados según el módulo, así que lo exportado puede no sonar como lo escuchado. La exportación desde el motor nativo está escrita y sin conectar (`native_offline_bounce_service.dart`).

**Hecho cuando:**

- La canción de referencia exportada y la reproducida difieren menos de −60 dBFS.
- Se retiran los caminos antiguos, o queda escrito por qué siguen.

<a id="est-055"></a>

#### EST-055 · Banco de instrumentos de calidad con licencia compatible

[#1600](https://github.com/Nicolas11Leon/Tunner/issues/1600) · P0 · Fase 2 · Producción · Tamaño M · Depende de: nada

**Problema.** Todo suena con un banco de 6 MB (`TimGM6mb.sf2`) publicado bajo GPL 2.0, mientras que Tunner usa AGPL v3.

**Hecho cuando:**

- Un ADR compara al menos tres bancos por sonido, tamaño y licencia.
- Batería, bajo, piano, guitarra y cuerdas se eligen en una escucha a ciegas.
- La licencia permite distribuirlo con Tunner.

<a id="est-056"></a>

#### EST-056 · Elegir un instrumento por pista y que suene

[#1601](https://github.com/Nicolas11Leon/Tunner/issues/1601) · P0 · Fase 2 · Producción · Tamaño M · Depende de: [EST-054](#est-054), [EST-055](#est-055) · Relacionado: [#1350](https://github.com/Nicolas11Leon/Tunner/issues/1350)

**Problema.** `instrumentMap` figura en el MCP, pero ningún código lo lee, y la partitura suena con un único timbre. El servicio para usar varios bancos a la vez está escrito y sin conectar (`multi_soundfont_bank_service.dart`).

**Hecho cuando:**

- Cada pista suena con su instrumento en la app, en el WAV y en el MIDI.
- Cambiarlo durante la reproducción no produce cortes.

<a id="est-057"></a>

#### EST-057 · Máster estéreo y pistas separadas reales

[#1602](https://github.com/Nicolas11Leon/Tunner/issues/1602) · P0 · Fase 2 · Producción · Tamaño M · Depende de: [EST-054](#est-054) · Relacionado: [#1408](https://github.com/Nicolas11Leon/Tunner/issues/1408), [#1517](https://github.com/Nicolas11Leon/Tunner/issues/1517)

**Problema.** Las pistas exportadas no son las de la canción: la app rellena las que faltan ([EST-014](#est-014)), y el MCP entrega copias de la mezcla o cuatro pistas fijas. El audio sale a 16 bits y 44,1 kHz, y el máster de la Bóveda pierde el estéreo ([#1517](https://github.com/Nicolas11Leon/Tunner/issues/1517)).

**Hecho cuando:**

- Se exporta WAV estéreo de 24 bits a 48 kHz, y la suma de las pistas reconstruye la mezcla.
- Cada pista contiene solo su instrumento.

<a id="est-058"></a>

#### EST-058 · Volumen final medido y controlado

[#1603](https://github.com/Nicolas11Leon/Tunner/issues/1603) · P1 · Fase 2 · Producción · Tamaño M · Depende de: [EST-057](#est-057)

**Problema.** El archivo que exporta el MCP sale a −6,7 dBFS de media, sin medir ni limitar el volumen final.

**Hecho cuando:**

- El volumen integrado coincide con un medidor de referencia ITU-R BS.1770, con ±0,1 LU de error.
- El pico real no supera −1 dBTP.
- El usuario puede elegir un objetivo, como −14 LUFS.

### EST-E07. Producción de primer nivel

**Fase 3** · [#1542](https://github.com/Nicolas11Leon/Tunner/issues/1542)

Grabar, tocar, automatizar y ampliar Tunner como en un estudio profesional.

**Drivers**

- El creador quiere llevar la producción al primer nivel antes de abrirla a la IA.
- Hoy no hay entrada MIDI real, automatización ni plugins de terceros.

**Killers**

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| Un plugin de terceros cierra Tunner | Un solo cierre en las pruebas | Los plugins corren en un proceso aparte; si no es viable, no se publican |
| La latencia impide tocar o cantar encima | La toma queda más de 5 ms desalineada tras calibrar | Revisar el modo de audio de esa plataforma antes de seguir |

**Trade-offs**

| Decisión | Se gana | Se pierde |
|---|---|---|
| Plugins solo en escritorio | Acceso al catálogo que ya usan los productores | El móvil se queda con los instrumentos propios |
| Investigar antes de comprometer los plugins | Se conoce el coste real antes de prometerlo | La función llega más tarde |

**Documentos de la épica:** Investigación y ADR de plugins, ADR de automatización, documento técnico de latencia, un caso de uso por función.

<a id="est-059"></a>

#### EST-059 · Teclados y controladores MIDI en toda la app

[#1604](https://github.com/Nicolas11Leon/Tunner/issues/1604) · P0 · Fase 3 · Producción · Tamaño L · Depende de: [EST-044](#est-044), [EST-048](#est-048) · Relacionado: [#1524](https://github.com/Nicolas11Leon/Tunner/issues/1524)

**Problema.** Ningún componente abre un puerto MIDI del sistema. El servicio de la consola DJ interpreta mensajes, pero nada se los envía.

**Hecho cuando:**

- Un teclado USB toca la pista elegida en Linux, Windows y macOS.
- Desconectarlo y volver a conectarlo no exige reiniciar.
- Lo tocado se graba y se puede cuantizar después.

<a id="est-060"></a>

#### EST-060 · Compensar la latencia al grabar por capas

[#1605](https://github.com/Nicolas11Leon/Tunner/issues/1605) · P0 · Fase 3 · Producción · Tamaño L · Depende de: [EST-048](#est-048) · Relacionado: [#1411](https://github.com/Nicolas11Leon/Tunner/issues/1411), [#1512](https://github.com/Nicolas11Leon/Tunner/issues/1512), [#1532](https://github.com/Nicolas11Leon/Tunner/issues/1532)

**Problema.** La Bóveda ya calibra la latencia por dispositivo, y sin calibrar no deja grabar (`vault_overdub_service.dart`). La alineación real en cada equipo está sin medir ([#1532](https://github.com/Nicolas11Leon/Tunner/issues/1532)).

**Hecho cuando:**

- La segunda toma queda alineada con la primera, con 5 ms de error máximo en el equipo de referencia.
- La calibración guardada sirve para todo el estudio.
- Quien no consiga calibrar puede ajustar la alineación a mano.

<a id="est-061"></a>

#### EST-061 · Automatización de volumen, panorama y efectos

[#1606](https://github.com/Nicolas11Leon/Tunner/issues/1606) · P1 · Fase 3 · Producción · Tamaño L · Depende de: [EST-054](#est-054), [EST-045](#est-045)

**Problema.** No existe automatización por pista. El «Panel de Automatizaciones» actual contiene rutinas de práctica.

**Hecho cuando:**

- Se dibujan y editan curvas sobre cada pista, y suenan igual al reproducir y al exportar.
- El panel de rutinas cambia de nombre para no confundirse con esta función.

<a id="est-062"></a>

#### EST-062 · Efectos por pista y buses de envío

[#1607](https://github.com/Nicolas11Leon/Tunner/issues/1607) · P1 · Fase 3 · Producción · Tamaño L · Depende de: [EST-054](#est-054)

**Problema.** Los efectos existen en módulos sueltos, como el rack y la consola DJ, pero no como cadena de cada pista de la canción. Un filtro, un coro, un saturador y una modulación están escritos y sin conectar.

**Hecho cuando:**

- Cada pista admite ecualizador, compresor, reverberación y retardo, en el orden que elija el usuario.
- Hay buses compartidos y ajustes que se guardan.

<a id="est-063"></a>

#### EST-063 · Compensar la latencia de los efectos

[#1608](https://github.com/Nicolas11Leon/Tunner/issues/1608) · P1 · Fase 3 · Producción · Tamaño M · Depende de: [EST-062](#est-062)

**Problema.** El motor no compensa el retraso que añade cada efecto.

**Hecho cuando:**

- Dos pistas iguales, una de ellas con un efecto que añade retraso, siguen alineadas a la muestra.

<a id="est-064"></a>

#### EST-064 · Sampler y secuenciador por pasos

[#1609](https://github.com/Nicolas11Leon/Tunner/issues/1609) · P1 · Fase 3 · Producción · Tamaño L · Depende de: [EST-044](#est-044), [EST-054](#est-054)

**Problema.** El sampler actual vive en la consola DJ y en la Bóveda. Un secuenciador de 16 pasos y un arpegiador están escritos y sin conectar, aunque sus issues se cerraron ([#736](https://github.com/Nicolas11Leon/Tunner/issues/736) y [#737](https://github.com/Nicolas11Leon/Tunner/issues/737)).

**Hecho cuando:**

- Un sonido se arrastra a un pad, se recorta y se toca.
- Un patrón de 16 pasos se guarda como clip de la canción.

<a id="est-065"></a>

#### EST-065 · Edición de audio en los clips

[#1610](https://github.com/Nicolas11Leon/Tunner/issues/1610) · P1 · Fase 3 · Producción · Tamaño L · Depende de: [EST-044](#est-044) · Relacionado: [#651](https://github.com/Nicolas11Leon/Tunner/issues/651), [#1412](https://github.com/Nicolas11Leon/Tunner/issues/1412)

**Problema.** Los clips no tienen fundidos visibles ni recorte desde los bordes ([#1412](https://github.com/Nicolas11Leon/Tunner/issues/1412)), y el cambio de tempo deja artefactos ([#651](https://github.com/Nicolas11Leon/Tunner/issues/651)). La normalización, el recorte de silencios y la grabación por tramos están escritos y sin conectar.

**Hecho cuando:**

- Se puede recortar, dividir, fundir, cambiar tempo y tono, y elegir la mejor parte de varias tomas.
- El archivo original nunca se modifica.

<a id="est-066"></a>

#### EST-066 · Investigar la carga de plugins CLAP y VST3

[#1611](https://github.com/Nicolas11Leon/Tunner/issues/1611) · P1 · Fase 3 · Producción · Tamaño M · Depende de: [EST-054](#est-054)

**Problema.** Tunner no carga plugins de terceros, habituales en la producción musical.

**Hecho cuando:**

- Un prototipo carga un plugin CLAP en un proceso aparte y sobrevive a su cierre inesperado.
- El ADR recoge licencias, plataformas, latencia y coste.

<a id="est-067"></a>

#### EST-067 · Cargar plugins de terceros en escritorio

[#1612](https://github.com/Nicolas11Leon/Tunner/issues/1612) · P1 · Fase 3 · Producción · Tamaño L · Depende de: [EST-066](#est-066), [EST-063](#est-063)

**Problema.** Depende del resultado de la investigación anterior.

**Hecho cuando:**

- Los plugins se detectan, se cargan, se automatizan y se guardan con el proyecto.
- Si un plugin falla, la app sigue abierta y el proyecto queda intacto.
- Si falta un plugin, el proyecto se abre igual y lo avisa.

<a id="est-068"></a>

#### EST-068 · Congelar pistas para ahorrar CPU

[#1613](https://github.com/Nicolas11Leon/Tunner/issues/1613) · P2 · Fase 3 · Producción · Tamaño M · Depende de: [EST-062](#est-062)

**Problema.** Con muchas pistas y efectos, un equipo modesto puede no dar abasto en tiempo real.

**Hecho cuando:**

- Una pista congelada suena igual, deja de consumir proceso y se puede volver a editar.

<a id="est-069"></a>

#### EST-069 · Prueba de cierre: voz o guitarra sobre la canción

[#1614](https://github.com/Nicolas11Leon/Tunner/issues/1614) · P0 · Fase 3 · Producción · Tamaño M · Depende de: [EST-053](#est-053), [EST-059](#est-059), [EST-060](#est-060), [EST-062](#est-062), [EST-061](#est-061)

**Problema.** El segundo hito se cierra con una grabación real sobre la canción del primero.

**Hecho cuando:**

- Se graba, corrige, mezcla y exporta una toma real sobre la canción del primer hito.
- La toma queda alineada y sin cortes.

### EST-E08. La IA produce por MCP

**Fase 4** · [#1543](https://github.com/Nicolas11Leon/Tunner/issues/1543)

Pedir una canción y recibirla escrita en el estudio, con notas, acordes e instrumentos editables.

**Drivers**

- Es la meta del proyecto: que la IA componga con conocimiento musical.
- El servidor MCP ya existe y protege bien los archivos del usuario.
- Será la única función que use internet.

**Killers**

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| La música es correcta pero no interesa | La escucha con músicos baja de 3,5 sobre 5 | Mejorar herramientas y guías antes de añadir funciones |
| Se envía música del usuario sin que lo sepa | Cualquier envío sin permiso previo | No se publica la versión |

**Trade-offs**

| Decisión | Se gana | Se pierde |
|---|---|---|
| La IA usa los mismos servicios que la interfaz | Todo lo que crea se puede ver, editar y deshacer | Menos sorpresa sonora que un modelo que genera audio directamente |
| La IA llega después de la producción | Trabaja sobre instrumentos y mezcla de calidad | La función más llamativa tarda más en estar lista |

**Documentos de la épica:** Caso de uso de composición con IA, ADR del asistente y sus permisos, documento de evaluación musical.

<a id="est-070"></a>

#### EST-070 · La IA trabaja sobre la canción abierta

[#1615](https://github.com/Nicolas11Leon/Tunner/issues/1615) · P0 · Fase 4 · Producción · Tamaño L · Depende de: [EST-069](#est-069), [EST-051](#est-051)

**Problema.** El MCP compone en su propia carpeta. El puente con la app abierta existe en el código, pero esta auditoría no lo comprobó.

**Hecho cuando:**

- Cada cambio de la IA aparece en el estudio al momento, marcado como suyo.
- Una sola acción de deshacer revierte lo que hizo en esa petición.
- La IA no puede tocar otro proyecto ni archivos fuera de él.

<a id="est-071"></a>

#### EST-071 · Herramientas MCP de producción

[#1616](https://github.com/Nicolas11Leon/Tunner/issues/1616) · P0 · Fase 4 · Producción · Tamaño L · Depende de: [EST-070](#est-070)

**Problema.** Las herramientas actuales escriben notas y acordes, pero no manejan clips, secciones, mezcla ni automatización de una canción.

**Hecho cuando:**

- Todo lo que se hace en el estudio se puede pedir por MCP, con los mismos servicios internos.
- Cada herramienta valida antes de escribir y explica sus errores.

<a id="est-072"></a>

#### EST-072 · Un solo servidor MCP con conjuntos pequeños por tarea

[#1617](https://github.com/Nicolas11Leon/Tunner/issues/1617) · P1 · Fase 4 · Producción · Tamaño M · Depende de: nada

**Problema.** Hay dos servidores, y el conjunto completo tiene 192 herramientas: unos 27.000 tokens solo para describirlas. Además, algunas direcciones de recursos salen mal formadas.

**Hecho cuando:**

- Queda un solo servidor.
- El conjunto de composición y producción no supera 30 herramientas.
- Nombres, esquemas y direcciones siguen una misma convención, comprobada en CI.

<a id="est-073"></a>

#### EST-073 · Panel Asistente con permiso explícito

[#1618](https://github.com/Nicolas11Leon/Tunner/issues/1618) · P0 · Fase 4 · Producción · Tamaño L · Depende de: [EST-070](#est-070)

**Problema.** Es la única función que usará internet y todavía no existe dentro de la app.

**Hecho cuando:**

- Antes del primer uso explica qué datos se envían y a quién, y pide permiso.
- La clave se guarda en el almacén seguro del sistema, nunca en el proyecto.
- Sin conexión, el resto de la app funciona igual.

<a id="est-074"></a>

#### EST-074 · Evaluación musical de lo que compone la IA

[#1619](https://github.com/Nicolas11Leon/Tunner/issues/1619) · P0 · Fase 4 · Notación · Tamaño M · Depende de: [EST-024](#est-024), [EST-020](#est-020), [EST-071](#est-071)

**Problema.** No hay forma de saber si la IA compone mejor o peor de una versión a otra.

**Hecho cuando:**

- Treinta peticiones fijas se puntúan con comprobaciones automáticas de tonalidad, compás, tesitura, voces y estructura.
- Al menos tres músicos escuchan una muestra a ciegas.
- Los resultados de cada versión quedan guardados.

<a id="est-075"></a>

#### EST-075 · De tarareo a melodía editable

[#1620](https://github.com/Nicolas11Leon/Tunner/issues/1620) · P1 · Fase 4 · Notación · Tamaño M · Depende de: [EST-044](#est-044) · Relacionado: [#1443](https://github.com/Nicolas11Leon/Tunner/issues/1443), [#1445](https://github.com/Nicolas11Leon/Tunner/issues/1445), [#1446](https://github.com/Nicolas11Leon/Tunner/issues/1446), [#1447](https://github.com/Nicolas11Leon/Tunner/issues/1447)

**Problema.** La transcripción existe, pero esta auditoría no la midió con voz real, y su resultado no llega a una pista de la canción.

**Hecho cuando:**

- En 20 tarareos de prueba, al menos el 85 % de las notas tiene altura y posición correctas.
- El resultado entra como pista nueva, con las notas dudosas marcadas.

<a id="est-076"></a>

#### EST-076 · Guía para conectar asistentes de IA

[#1621](https://github.com/Nicolas11Leon/Tunner/issues/1621) · P1 · Fase 4 · Plataforma · Tamaño S · Depende de: [EST-072](#est-072)

**Problema.** La guía actual (`docs/06_guides/mcp_antigravity_and_claude_setup.md`) describe los servidores y herramientas de hoy, y solo está en español.

**Hecho cuando:**

- Una persona conecta un asistente siguiendo la guía, sin ayuda.
- Incluye ejemplos de peticiones y los límites de cada herramienta.

<a id="est-077"></a>

#### EST-077 · La IA prepara una mezcla DJ

[#1622](https://github.com/Nicolas11Leon/Tunner/issues/1622) · P2 · Fase 4 · DJ · Tamaño M · Depende de: [EST-072](#est-072)

**Problema.** El servidor incluye herramientas de la consola DJ, pero esta auditoría solo probó las de composición.

**Hecho cuando:**

- A partir de dos canciones del usuario, la IA ajusta tempo, propone el punto de mezcla y la deja lista en la consola.
- El usuario puede cambiarla antes de reproducirla.

<a id="est-078"></a>

#### EST-078 · La IA crea una rutina de práctica

[#1623](https://github.com/Nicolas11Leon/Tunner/issues/1623) · P2 · Fase 4 · Práctica y aprendizaje · Tamaño M · Depende de: [EST-072](#est-072)

**Problema.** El servidor incluye herramientas de ejercicios y lecciones, pero esta auditoría solo probó las de composición.

**Hecho cuando:**

- A partir de una canción y un instrumento, la IA crea una rutina con pasajes a tempo lento.
- La rutina se abre en Aprender y respeta el registro del instrumento.

<a id="est-079"></a>

#### EST-079 · Prueba de cierre: la IA produce la canción del primer hito

[#1624](https://github.com/Nicolas11Leon/Tunner/issues/1624) · P0 · Fase 4 · Producción · Tamaño M · Depende de: [EST-071](#est-071), [EST-073](#est-073), [EST-074](#est-074)

**Problema.** El tercer hito demuestra que la IA produce con el mismo nivel que una persona en el estudio.

**Hecho cuando:**

- A partir de una petición en lenguaje normal, la IA crea completa la canción del UC-873.
- Pasa las mismas comprobaciones que la canción hecha a mano.
- El usuario cambia una pista a mano y la IA hace una variación que respeta ese cambio.

### EST-E09. Arquitectura y rendimiento

**Fases 1 y 2** · [#1544](https://github.com/Nicolas11Leon/Tunner/issues/1544)

Que el estudio se pueda construir sin arrastrar el afinador y sin perder velocidad.

**Drivers**

- 95 archivos dependen de `TunerViewModel`.
- CI no vigila el arranque, el consumo en reposo ni los cortes de audio.

**Killers**

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| Reorganizar código sin fin | Un PR que no mejora ninguna medida ni desbloquea un issue de la fase | Solo se reorganiza lo que otro issue necesita |

**Trade-offs**

| Decisión | Se gana | Se pierde |
|---|---|---|
| Separar por partes, dentro de otros issues | Riesgo bajo y avance continuo | Los archivos grandes desaparecen poco a poco |

**Documentos de la épica:** ADR de separación de la sesión de canción, documento de presupuestos de rendimiento.

<a id="est-080"></a>

#### EST-080 · Sacar la canción y el transporte de `TunerViewModel`

[#1625](https://github.com/Nicolas11Leon/Tunner/issues/1625) · P1 · Fase 1 · Plataforma · Tamaño L · Depende de: nada

**Problema.** 95 archivos dependen de `TunerViewModel`, que reúne afinador, partitura, reproducción, grabación y preferencias.

**Hecho cuando:**

- La canción y el transporte viven en servicios propios, sin depender del afinador.
- El estudio se puede probar sin iniciar el micrófono.

<a id="est-081"></a>

#### EST-081 · Medir arranque, CPU, memoria y cortes de audio en CI

[#1626](https://github.com/Nicolas11Leon/Tunner/issues/1626) · P1 · Fase 1 · Plataforma · Tamaño M · Depende de: nada · Relacionado: [#1533](https://github.com/Nicolas11Leon/Tunner/issues/1533)

**Problema.** CI mide el procesamiento de señal, pero no el arranque, el consumo en reposo ni los cortes de audio.

**Hecho cuando:**

- CI mide arranque, consumo en reposo, memoria y cortes en una sesión de 30 minutos.
- Un empeoramiento repetido de más del 10 % pone el PR en rojo.

<a id="est-082"></a>

#### EST-082 · Dividir los 26 archivos de más de 700 líneas

[#1627](https://github.com/Nicolas11Leon/Tunner/issues/1627) · P2 · Fase 2 · Plataforma · Tamaño L · Depende de: nada

**Problema.** 26 archivos superan el límite que fija el proyecto.

**Hecho cuando:**

- Ningún archivo supera 700 líneas y el comportamiento no cambia.
- Cada división se hace dentro de un issue que ya toca ese archivo.

### EST-E10. Certificación y lanzamiento

**Fase 5** · [#1545](https://github.com/Nicolas11Leon/Tunner/issues/1545)

Que cualquier músico pueda instalar Tunner, entenderlo y producir con él en su plataforma.

**Drivers**

- Las cinco plataformas son objetivo por igual.
- Crecer exige que lo usen y lo mejoren personas ajenas al proyecto.

**Killers**

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| Publicar plataformas que nadie puede probar | Una plataforma sin una persona y un equipo asignados | Se publica como beta, con aviso claro |

**Trade-offs**

| Decisión | Se gana | Se pierde |
|---|---|---|
| Certificar con equipos reales | Menos fallos para el usuario | Depende de conseguir equipos y personas |

**Documentos de la épica:** Lista de certificación por plataforma, manual de usuario, ADR de generación de audio.

<a id="est-083"></a>

#### EST-083 · Certificar las cinco plataformas

[#1628](https://github.com/Nicolas11Leon/Tunner/issues/1628) · P1 · Fase 5 · Plataforma · Tamaño L · Depende de: [EST-053](#est-053)

**Problema.** Las cinco plataformas son objetivo por igual, pero la publicación automática no incluye iOS y esta auditoría solo probó Linux.

**Hecho cuando:**

- Cada plataforma completa el UC-873 en un equipo real, con audio, guardado y exportación.
- La que no se pueda probar se publica como beta.

<a id="est-084"></a>

#### EST-084 · Prueba con músicos reales

[#1629](https://github.com/Nicolas11Leon/Tunner/issues/1629) · P1 · Fase 5 · Plataforma · Tamaño M · Depende de: [EST-053](#est-053)

**Problema.** Hace falta saber si alguien ajeno al proyecto puede producir con Tunner sin ayuda.

**Hecho cuando:**

- Al menos cinco personas producen una canción corta sin ayuda.
- Los puntos donde se atascan entran en el backlog.
- La puntuación de facilidad de uso (SUS) supera 75 sobre 100.

<a id="est-085"></a>

#### EST-085 · Manual de usuario en dos idiomas

[#1630](https://github.com/Nicolas11Leon/Tunner/issues/1630) · P1 · Fase 5 · Plataforma · Tamaño M · Depende de: [EST-053](#est-053)

**Problema.** El manual actual describe la versión 1.0. No cubre el Estudio de canción ni existe en inglés.

**Hecho cuando:**

- Explica el recorrido completo del UC-873 con imágenes de la versión publicada.
- Se puede leer sin internet desde la app.

<a id="est-086"></a>

#### EST-086 · Decidir la generación directa de audio con IA

[#1631](https://github.com/Nicolas11Leon/Tunner/issues/1631) · P2 · Fase 5 · Producción · Tamaño M · Depende de: [EST-079](#est-079)

**Problema.** El creador quiere ofrecer también audio generado, una vez que la producción tenga nivel.

**Hecho cuando:**

- Un ADR compara modelos locales y servicios por calidad, licencia, privacidad, tamaño y coste.
- Un prototipo genera una pista que entra en la canción como clip de audio.

<a id="est-087"></a>

#### EST-087 · Abrir el proyecto a colaboradores

[#1632](https://github.com/Nicolas11Leon/Tunner/issues/1632) · P2 · Fase 5 · Plataforma · Tamaño S · Depende de: nada

**Problema.** El proyecto tiene un solo mantenedor, y crecer depende de que otras personas puedan aportar.

**Hecho cuando:**

- Una guía breve para montar el entorno, comprobada en un equipo limpio.
- Diez issues pequeños están marcados para empezar.

---

## 4. Issues ya abiertos

### 4.1 Los que solo falta comprobar

Su PR ya está fusionado en `qa`. Se cierran cuando alguien los compruebe en la app, dentro de [EST-009](#est-009).

| Issue | PR | Título |
|---|---|---|
| [#1314](https://github.com/Nicolas11Leon/Tunner/issues/1314) | [PR 1495](https://github.com/Nicolas11Leon/Tunner/pull/1495) | Fix CRITICAL silent recording failure when NativeAudioEngine is active + surface capture errors in UI |
| [#1316](https://github.com/Nicolas11Leon/Tunner/issues/1316) | [PR 1491](https://github.com/Nicolas11Leon/Tunner/pull/1491) | Fix CRITICAL frozen playback scrubber, elapsed time, Play/Pause icon & speed pills in PracticeRecordingPlayerModal |
| [#1323](https://github.com/Nicolas11Leon/Tunner/issues/1323) | [PR 1493](https://github.com/Nicolas11Leon/Tunner/pull/1493) | Fix CRITICAL silent no-op bug when tapping "Afinar" on a take while Live AutoTune switch is OFF |
| [#1332](https://github.com/Nicolas11Leon/Tunner/issues/1332) | [PR 1490](https://github.com/Nicolas11Leon/Tunner/pull/1490) | Fix CRITICAL frozen Master VU meter & Compressor GR meter via masterMeterStream |
| [#1340](https://github.com/Nicolas11Leon/Tunner/issues/1340) | [PR 1494](https://github.com/Nicolas11Leon/Tunner/pull/1494) | Fix broken "Cancelar" contract & make StudioRenameChannelModal a reactive Inspector de Canal |
| [#1346](https://github.com/Nicolas11Leon/Tunner/issues/1346) | [PR 1487](https://github.com/Nicolas11Leon/Tunner/pull/1487) | Fix CRITICAL vertical overflow crash on 128-preset .sf2 banks + add search & active-bank banner in InstrumentSoundFon... |
| [#1392](https://github.com/Nicolas11Leon/Tunner/issues/1392) | [PR 1488](https://github.com/Nicolas11Leon/Tunner/pull/1488) | Fix CRITICAL false-positive green 'Consonancia Pura (Lock)' & 'Microfono activo: 261.63 Hz' during silence/idle |
| [#1430](https://github.com/Nicolas11Leon/Tunner/issues/1430) | [PR 1496](https://github.com/Nicolas11Leon/Tunner/pull/1496) | Fix CRITICAL dropdown snap-back bug in OmrReviewDialog |
| [#1436](https://github.com/Nicolas11Leon/Tunner/issues/1436) | [PR 1492](https://github.com/Nicolas11Leon/Tunner/pull/1492) | Fix AlexandriaSongCatalogList tap bug leaving dummy melody in SongDecomposerModal |
| [#1456](https://github.com/Nicolas11Leon/Tunner/issues/1456) | [PR 1497](https://github.com/Nicolas11Leon/Tunner/pull/1497) | Fix CRITICAL non-reactive StudioPatchbayModal (missing ListenableBuilder) & header title truncation bug |
| [#1463](https://github.com/Nicolas11Leon/Tunner/issues/1463) | [PR 1498](https://github.com/Nicolas11Leon/Tunner/pull/1498) | Fix live reactivity bug in GuidedLessonsModal & _ActiveLessonPracticeView (mic toggle & out-of-tune pitch repaint) |

Otros dos issues tienen su PR fusionado, pero siguen abiertos porque el cambio no llegó a la app:

- [#1271](https://github.com/Nicolas11Leon/Tunner/issues/1271) ([PR 1499](https://github.com/Nicolas11Leon/Tunner/pull/1499)): el botón Simple/Pro se creó y ninguna pantalla lo muestra. Se completa con [EST-034](#est-034).
- [#1274](https://github.com/Nicolas11Leon/Tunner/issues/1274) ([PR 1489](https://github.com/Nicolas11Leon/Tunner/pull/1489)): el contraste se corrigió en una pieza que la app no usa. Se completa con [EST-031](#est-031).

### 4.2 Los que cambian de enfoque

Conservan su número y su contenido. Cada uno tiene un comentario que explica cómo encaja en el Estudio de canción.

| Issues | Cambio |
|---|---|
| [#1278](https://github.com/Nicolas11Leon/Tunner/issues/1278) | El inicio se organiza alrededor de «Nueva canción», proyectos recientes y plantillas ([EST-049](#est-049)) |
| [#1293](https://github.com/Nicolas11Leon/Tunner/issues/1293) a [#1298](https://github.com/Nicolas11Leon/Tunner/issues/1298) | La disposición de paneles se aplica a la ventana del estudio ([EST-045](#est-045)) |
| [#1353](https://github.com/Nicolas11Leon/Tunner/issues/1353) a [#1358](https://github.com/Nicolas11Leon/Tunner/issues/1358) | El mezclador unificado se construye como panel del estudio, no como ventana aparte |
| [#1407](https://github.com/Nicolas11Leon/Tunner/issues/1407) a [#1414](https://github.com/Nicolas11Leon/Tunner/issues/1414) | La línea de tiempo de la Bóveda pasa a ser la del estudio ([EST-044](#est-044)) |
| [#1416](https://github.com/Nicolas11Leon/Tunner/issues/1416) a [#1421](https://github.com/Nicolas11Leon/Tunner/issues/1421) y [#1423](https://github.com/Nicolas11Leon/Tunner/issues/1423) a [#1428](https://github.com/Nicolas11Leon/Tunner/issues/1428) | La vista y la edición de partitura se construyen dentro del estudio ([EST-047](#est-047)) |
| [#1443](https://github.com/Nicolas11Leon/Tunner/issues/1443) a [#1447](https://github.com/Nicolas11Leon/Tunner/issues/1447) | La transcripción termina en una pista de la canción ([EST-075](#est-075)) |
| [#1524](https://github.com/Nicolas11Leon/Tunner/issues/1524) | El MIDI Learn de la consola DJ usa el servicio MIDI común ([EST-059](#est-059)) |

### 4.3 Orden por fase y carril

La fase se asignó con estas reglas:

1. Van a la **fase 0** las pérdidas de datos, los fallos silenciosos y los datos falsos, sea cual sea su prioridad original.
2. Van a la **fase 1** las mejoras de interfaz de los módulos que no cambian de sitio.
3. Van a la **fase 2** las que forman parte del Estudio de canción o dependen de él.
4. Van a la **fase 3** las funciones avanzadas y las de prioridad P2 o P3.

Los títulos se conservan en su idioma original, para encontrarlos en GitHub.

<a id="fase-0"></a>

#### Fase 0: base confiable (33 issues)

| Issue | Prioridad | Carril | Módulo o área | Título |
|---|---|---|---|---|
| [#1315](https://github.com/Nicolas11Leon/Tunner/issues/1315) | P0 | Producción | `practice_recorder` | Save takes into dedicated Documentos/Tunner/Grabaciones/ folder & display immediate save confirmation bar with [Escuc... |
| [#1333](https://github.com/Nicolas11Leon/Tunner/issues/1333) | P0 | Producción | Consola maestra | Fix broken relative REC MASTER path (recordings/master_mix_<ms>.wav) & add save confirmation + "Abrir carpeta" |
| [#1407](https://github.com/Nicolas11Leon/Tunner/issues/1407) | P0 | Producción | `media_vault` | Fix CRITICAL 163 px Playhead & Scrub Ruler alignment bug in MediaVaultTimelinePanel |
| [#1408](https://github.com/Nicolas11Leon/Tunner/issues/1408) | P0 | Producción | `media_vault` | Resolve file-backed audio mixdown dead-end & build clean Export dialog with Save-As + real OS path + [Abrir carpeta] |
| [#1507](https://github.com/Nicolas11Leon/Tunner/issues/1507) | P0 | Producción | `modular_rack` | Evitar que Guardar en el rack sustituya otra obra con nombre equivalente |
| [#1508](https://github.com/Nicolas11Leon/Tunner/issues/1508) | P0 | Producción | `project_format` | Abrir desde Archivo los paquetes .tunner del rack sin perder la sesión activa |
| [#1512](https://github.com/Nicolas11Leon/Tunner/issues/1512) | P0 | Producción | `practice_recorder` | Grabar una segunda toma sobre la primera sin perder el acompañamiento |
| [#1517](https://github.com/Nicolas11Leon/Tunner/issues/1517) | P0 | Producción | `media_vault` | Conservar el estéreo del máster al exportar WAV, FLAC y MP3 desde la Bóveda |
| [#1318](https://github.com/Nicolas11Leon/Tunner/issues/1318) | P1 | Producción | `practice_recorder` | Implement safe Delete with confirmation, disk WAV cleanup & synchronized _multiTrackSession.takes removal |
| [#1325](https://github.com/Nicolas11Leon/Tunner/issues/1325) | P1 | Producción | `vocal_autotune` | Fix hardcoded lying _activePresetId = 'natural' & preserve isEnabled / custom a4Reference on preset tap |
| [#1328](https://github.com/Nicolas11Leon/Tunner/issues/1328) | P1 | Producción | `vocal_autotune` | Fix broken A/B Bypass state desync & display honest Live Monitoring + Headphone Safety status |
| [#1342](https://github.com/Nicolas11Leon/Tunner/issues/1342) | P1 | Producción | Canales | Add channel-delete confirmation, empty-name validation & auto-connect on "Crear Canal" |
| [#1349](https://github.com/Nicolas11Leon/Tunner/issues/1349) | P1 | Producción | `audio_synthesizer` | Expose real saved folder path + [Abrir carpeta] / [Compartir] & guard 0-file export in AudioMidiExportModal |
| [#1509](https://github.com/Nicolas11Leon/Tunner/issues/1509) | P1 | Producción | `media_vault` | Detectar y recuperar audio ausente al trasladar un paquete de la Bóveda |
| [#1510](https://github.com/Nicolas11Leon/Tunner/issues/1510) | P1 | Producción | `persistence` | Comprobar recuperación coherente al interrumpir una toma o un guardado |
| [#1513](https://github.com/Nicolas11Leon/Tunner/issues/1513) | P1 | Producción | `media_vault` | Detener el avance engañoso del cabezal cuando Play no entrega audio |
| [#1520](https://github.com/Nicolas11Leon/Tunner/issues/1520) | P1 | Producción | `media_vault` | Evitar eventos inventados o desplazados en la exportación simbólica de la Bóveda |
| [#1438](https://github.com/Nicolas11Leon/Tunner/issues/1438) | P1 | Notación | `song_library` | Fix SongDecomposerModal redundant 4-stem UI, silent 'Do4 Re4 Mi4 Sol4' fallback & bottom CTA tab mismatch |
| [#1444](https://github.com/Nicolas11Leon/Tunner/issues/1444) | P1 | Notación | `transcription` | Replace silent "0 notas" empty-score success with actionable recovery guidance |
| [#1427](https://github.com/Nicolas11Leon/Tunner/issues/1427) | P2 | Notación | `score_editor` | Fix applyDoricoQuickCommand() silent invalid input + sendActiveScoreToPatchbayChannelA() fake success |
| [#1399](https://github.com/Nicolas11Leon/Tunner/issues/1399) | P0 | DJ | `dj_console` | Wire live Stems DSP (syncDeckEffects) & add per-stem gain sliders in Pro Stems tab |
| [#1400](https://github.com/Nicolas11Leon/Tunner/issues/1400) | P1 | DJ | `dj_console` | Fix silent DJ recording on file-backed local tracks, unify auto-save behavior & show full saved path + [Abrir carpeta] |
| [#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523) | P1 | DJ | `dj_console` | Investigar cinco bloques consecutivos sin señal en la mezcla continua de dos decks |
| [#1360](https://github.com/Nicolas11Leon/Tunner/issues/1360) | P0 | Práctica y aprendizaje | `tuner` | Eliminate duplicated readout & reconcile mismatched in-tune thresholds across EssentialTunerPanel and StrobeTunerWidget |
| [#1473](https://github.com/Nicolas11Leon/Tunner/issues/1473) | P0 | Práctica y aprendizaje | `exercise_generator` | Fix broken post-generation handoff (widget.onNavigateToTab?.call(4) never passed by callers) |
| [#1364](https://github.com/Nicolas11Leon/Tunner/issues/1364) | P1 | Práctica y aprendizaje | `tuner` | Fix MicrophoneCalibrationModal dBFS gate marker math, missing Mic toggle & silent calibration result + Simple room pr... |
| [#1381](https://github.com/Nicolas11Leon/Tunner/issues/1381) | P1 | Práctica y aprendizaje | `acoustic_lab` | Fix misleading 0 Hz / 0.0% idle metrics & render unused HarmonicBarEntity.intervalLabels |
| [#1386](https://github.com/Nicolas11Leon/Tunner/issues/1386) | P1 | Práctica y aprendizaje | `chord_analyzer` | Replace two-switch silent failure trap with a single unified "Escuchar Acordes" toggle + error banner |
| [#1388](https://github.com/Nicolas11Leon/Tunner/issues/1388) | P1 | Práctica y aprendizaje | `chord_analyzer` | Fix hardcoded green 'SIGNALBUS: PUERTO POLIFÓNICO CONECTADO' & silent fallback to La (root 9) + audio drop errors |
| [#1529](https://github.com/Nicolas11Leon/Tunner/issues/1529) | P1 | Plataforma | Integración continua | Corregir la prueba de captura del afinador y comprobar Simple y Pro por separado |
| [#1284](https://github.com/Nicolas11Leon/Tunner/issues/1284) | P2 | Plataforma | `navigation` | Fix MainShellNavigationTree recording state check & WAV tap behavior |
| [#1530](https://github.com/Nicolas11Leon/Tunner/issues/1530) | P2 | Plataforma | Integración continua | Recuperar las dos comprobaciones de iconos del sistema de diseño |
| [#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531) | P2 | Plataforma | Integración continua | Usar el registrador inyectado en la composición de entrada y salida de audio |

<a id="fase-1"></a>

#### Fase 1: núcleo común (49 issues)

| Issue | Prioridad | Carril | Módulo o área | Título |
|---|---|---|---|---|
| [#1324](https://github.com/Nicolas11Leon/Tunner/issues/1324) | P0 | Producción | `vocal_autotune` | Redesign VocalAutoTuneModal (1,175 LOC) into 2 clean tabs ([En Vivo] / [Afinar Toma]) with Simple Mode default |
| [#1317](https://github.com/Nicolas11Leon/Tunner/issues/1317) | P1 | Producción | `practice_recorder` | Build in-recorder "Mis Tomas (N)" Library drawer with Play, Rename, Export/Share & Copy Path |
| [#1319](https://github.com/Nicolas11Leon/Tunner/issues/1319) | P1 | Producción | `practice_recorder` | Fix PracticeRecorderDock context.select rebuild storm & simplify Simple Mode bar |
| [#1326](https://github.com/Nicolas11Leon/Tunner/issues/1326) | P1 | Producción | `vocal_autotune` | Add always-visible Detected Pitch → Corrected Pitch visual meter |
| [#1327](https://github.com/Nicolas11Leon/Tunner/issues/1327) | P1 | Producción | `vocal_autotune` | Fix broken Play/Pause reactivity & per-take [Original / Afinada] A/B audition in [Afinar Toma] tab |
| [#1334](https://github.com/Nicolas11Leon/Tunner/issues/1334) | P1 | Producción | Consola maestra | Build Simple "Audio y Dispositivos" view vs. Advanced 3-Tab Pro Console (Hardware & Reloj · Master DSP · Matriz de Bu... |
| [#1335](https://github.com/Nicolas11Leon/Tunner/issues/1335) | P1 | Producción | Consola maestra | Expose Sample Rate (44.1/48/96 kHz), CUE Headphone Output Device, Device Status & Error Handling in HardwareEndpoints... |
| [#1336](https://github.com/Nicolas11Leon/Tunner/issues/1336) | P1 | Producción | Consola maestra | Fix un-toggleable _PracticeBinauralPannerControl, Limiter slider disk-thrash bug & duplicate channel routing |
| [#1337](https://github.com/Nicolas11Leon/Tunner/issues/1337) | P2 | Producción | Consola maestra | Purge leaked Jira/Phase/C11 dev jargon & tokenize GainRampControl |
| [#1338](https://github.com/Nicolas11Leon/Tunner/issues/1338) | P2 | Producción | Consola maestra | Fix MasterClockPanel identical -/+ BPM icons & responsive stacking |
| [#1511](https://github.com/Nicolas11Leon/Tunner/issues/1511) | P2 | Producción | `project_format` | Aclarar qué afinación se aplica al reabrir un proyecto |
| [#1521](https://github.com/Nicolas11Leon/Tunner/issues/1521) | P2 | Producción | `media_vault` | Distinguir BPM y tonalidad estimados de valores predeterminados en clips breves |
| [#1431](https://github.com/Nicolas11Leon/Tunner/issues/1431) | P1 | Notación | `universal_importer` | Unify supported format labels across all 5 import surfaces into two plain groups (Partituras & Audio) |
| [#1432](https://github.com/Nicolas11Leon/Tunner/issues/1432) | P1 | Notación | `universal_importer` | Contextualize PdfImportOptionsPanel (show only when .pdf selected), fix spinner placement & show success summary |
| [#1443](https://github.com/Nicolas11Leon/Tunner/issues/1443) | P1 | Notación | `transcription` | Fix misleading "Transformar Archivo (MP3/WAV)" CTA & build stepped offline Transcription Progress Sheet |
| [#1398](https://github.com/Nicolas11Leon/Tunner/issues/1398) | P0 | DJ | `dj_console` | Unify split-brain DjStudioWorkstationView & DjConsoleModal into one shared workspace with clean Simple / Pro mode |
| [#1522](https://github.com/Nicolas11Leon/Tunner/issues/1522) | P1 | DJ | `dj_console` | Mantener Play y Cue accesibles en ambas entradas de la cabina DJ |
| [#1525](https://github.com/Nicolas11Leon/Tunner/issues/1525) | P1 | DJ | `dj_console` | Conservar los perfiles MIDI al cerrar y volver a abrir la consola |
| [#1361](https://github.com/Nicolas11Leon/Tunner/issues/1361) | P1 | Práctica y aprendizaje | `tuner` | Trim TunerScreen Simple AppBar to 3 items & decongest _buildProActions (22 icons -> grouped menu) |
| [#1362](https://github.com/Nicolas11Leon/Tunner/issues/1362) | P1 | Práctica y aprendizaje | `tuner` | Add live mic level indicator, distinct "Mic apagado / Señal muy baja / Permiso denegado" states & active A4 Tone visu... |
| [#1363](https://github.com/Nicolas11Leon/Tunner/issues/1363) | P1 | Práctica y aprendizaje | `tuner` | Promote 1-tap Open-String Reference Buttons onto Simple Tuner when a stringed instrument is selected |
| [#1368](https://github.com/Nicolas11Leon/Tunner/issues/1368) | P1 | Práctica y aprendizaje | `metronome` | Create dedicated MetronomeControlModal reachable from Simple Mode with Play/Stop, Beat LEDs & BPM presets |
| [#1369](https://github.com/Nicolas11Leon/Tunner/issues/1369) | P1 | Práctica y aprendizaje | `metronome` | Upgrade TapTempoModal with Start/Stop metronome, audible tap click, fine nudge (-1/+1, -5/+5) & on-screen shortcut hints |
| [#1370](https://github.com/Nicolas11Leon/Tunner/issues/1370) | P1 | Práctica y aprendizaje | `metronome` | Expose Subdivisions, Beat Accents, Click Volume & Count-In in Metronome Advanced drawer |
| [#1371](https://github.com/Nicolas11Leon/Tunner/issues/1371) | P1 | Práctica y aprendizaje | `metronome` | Wire Progressive BPM Ramp (startProgressiveBpmRamp) & Slow Practice (toggleSlowPractice) into Metronome Advanced drawer |
| [#1374](https://github.com/Nicolas11Leon/Tunner/issues/1374) | P1 | Práctica y aprendizaje | `drone` | Pin Play/Stop transport + active Note/Hz + Volume slider at top of HarmonicDroneModal |
| [#1375](https://github.com/Nicolas11Leon/Tunner/issues/1375) | P1 | Práctica y aprendizaje | `drone` | Add 1-tap Musical Drone Presets & "Igualar a mi nota actual" + sensible Oct 2–5 default stepper |
| [#1464](https://github.com/Nicolas11Leon/Tunner/issues/1464) | P1 | Práctica y aprendizaje | `guided_lessons` | Move developer JSON StudyPlanControls out of Lesson Catalog slot 0 into Advanced menu & add structured Learning Path |
| [#1465](https://github.com/Nicolas11Leon/Tunner/issues/1465) | P1 | Práctica y aprendizaje | `guided_lessons` | Add "Siguiente Lección" & "Ver Reporte" progression CTAs to Lesson Completion card |
| [#1365](https://github.com/Nicolas11Leon/Tunner/issues/1365) | P2 | Práctica y aprendizaje | `tuner` | Fix ConcertPitchSelectorModal diapason tone leak on dismiss & TemperamentSelectorModal 12-EDO root confusion |
| [#1384](https://github.com/Nicolas11Leon/Tunner/issues/1384) | P2 | Práctica y aprendizaje | `acoustic_lab` | Align ProductionAcousticLabWorkspaceView card copy honestly with actual 8-partial analyzer |
| [#1271](https://github.com/Nicolas11Leon/Tunner/issues/1271) | P0 | Plataforma | Sistema de diseño | Default app experience to Simple Mode (AppDisplayMode.essential) + reusable StudioExperienceModeToggle & StudioAdvanc... |
| [#1272](https://github.com/Nicolas11Leon/Tunner/issues/1272) | P0 | Plataforma | Sistema de diseño | Fix broken StudioIconId semantic mappings globally |
| [#1273](https://github.com/Nicolas11Leon/Tunner/issues/1273) | P1 | Plataforma | Sistema de diseño | Unify StudioThemeScope (StudioDesignTokens) and legacy TunnerThemePalette into a single source of truth |
| [#1274](https://github.com/Nicolas11Leon/Tunner/issues/1274) | P1 | Plataforma | Sistema de diseño | Fix light-mode bug in StudioTypographyLegibilityGuard & enforce >= 10 px minimum font size |
| [#1275](https://github.com/Nicolas11Leon/Tunner/issues/1275) | P1 | Plataforma | Sistema de diseño | Wire ResponsiveStudioBreakpoint & StudioUiScaleScope at app root |
| [#1279](https://github.com/Nicolas11Leon/Tunner/issues/1279) | P1 | Plataforma | `navigation` | Consolidate mobile/desktop shell navigation & fix mobile Settings/Tools parity |
| [#1280](https://github.com/Nicolas11Leon/Tunner/issues/1280) | P1 | Plataforma | `navigation` | Fix QuickActionDockWidget overlap, wrong icon, and silent pinned-tool taps |
| [#1281](https://github.com/Nicolas11Leon/Tunner/issues/1281) | P1 | Plataforma | `navigation` | Unify ToolSearchModal & ProCommandPaletteModal into one consistent Search/Command experience |
| [#1282](https://github.com/Nicolas11Leon/Tunner/issues/1282) | P1 | Plataforma | `navigation` | Reconcile contradictory keyboard shortcuts, fix PanicMuteIntent (0), and wire ContextualHelpSheet |
| [#1287](https://github.com/Nicolas11Leon/Tunner/issues/1287) | P1 | Plataforma | `audio_onboarding` | Add live microphone VU level meter & permission status to Onboarding Step 1 |
| [#1288](https://github.com/Nicolas11Leon/Tunner/issues/1288) | P1 | Plataforma | `audio_onboarding` | Add "Probar sonido" (440 Hz chime test tone) button to Onboarding Step 2 |
| [#1289](https://github.com/Nicolas11Leon/Tunner/issues/1289) | P1 | Plataforma | `audio_onboarding` | Add hot-plug "Refrescar dispositivos" button for newly connected USB interfaces/headsets |
| [#1290](https://github.com/Nicolas11Leon/Tunner/issues/1290) | P1 | Plataforma | `audio_onboarding` | Replace opaque English preset names with plain-Spanish goal cards + expandable engine specs |
| [#1308](https://github.com/Nicolas11Leon/Tunner/issues/1308) | P1 | Plataforma | `customization` | Sync ThemeCustomizationModal directly to StudioThemeScope & build Simple curated palette picker |
| [#1309](https://github.com/Nicolas11Leon/Tunner/issues/1309) | P1 | Plataforma | `customization` | Move misplaced "Métrica de Compás" out of ThemeCustomizationModal to Metronome/Score transport |
| [#1310](https://github.com/Nicolas11Leon/Tunner/issues/1310) | P1 | Plataforma | `customization` | Add delete confirmation, semantic icons & scrollable Export JSON dialog to ThemeCustomizationModal |
| [#1291](https://github.com/Nicolas11Leon/Tunner/issues/1291) | P2 | Plataforma | `audio_onboarding` | Style AudioOnboardingDialog with StudioThemeScope tokens, danger error banner & post-setup hint |
| [#1534](https://github.com/Nicolas11Leon/Tunner/issues/1534) | P2 | Plataforma | `navigation` | Verificar el acceso real a herramientas de estudio que solo aparecen en pruebas aisladas |

<a id="fase-2"></a>

#### Fase 2: estudio de canción (75 issues)

| Issue | Prioridad | Carril | Módulo o área | Título |
|---|---|---|---|---|
| [#1353](https://github.com/Nicolas11Leon/Tunner/issues/1353) | P0 | Producción | `mixer` | Consolidate duplicated TunerMixerModal & StemMixerModal into one reactive StudioStemMixerModal under lib/features/mix... |
| [#1320](https://github.com/Nicolas11Leon/Tunner/issues/1320) | P1 | Producción | `practice_recorder` | Wire orphaned Multitrack setTakeMute / setTakeSolo / setTakeGain controls into Advanced "Estudio Multipista" tab |
| [#1341](https://github.com/Nicolas11Leon/Tunner/issues/1341) | P1 | Producción | Canales | Hide StudioChannelPatchbayBarWidget & StudioModularPlugWidget jacks in Simple Mode behind "Enrutamiento: Automático" ... |
| [#1347](https://github.com/Nicolas11Leon/Tunner/issues/1347) | P1 | Producción | `audio_synthesizer` | Fix light-theme contrast, wrong guitar/lock/power icons & engine jargon in InstrumentSoundFontSelectorModal |
| [#1348](https://github.com/Nicolas11Leon/Tunner/issues/1348) | P1 | Producción | `audio_synthesizer` | Offload _previewNote synthesis off the UI thread & show honest audio-unavailable feedback |
| [#1354](https://github.com/Nicolas11Leon/Tunner/issues/1354) | P1 | Producción | `mixer` | Add accessible >= 40 px Mute/Solo controls, "Solo Activo [Quitar Todos]" banner & Minus-One notice |
| [#1355](https://github.com/Nicolas11Leon/Tunner/issues/1355) | P1 | Producción | `mixer` | Wire "Restablecer Mezcla" (MixerConsoleEntity.resetAll()) & Simple Mode slim layout |
| [#1356](https://github.com/Nicolas11Leon/Tunner/issues/1356) | P1 | Producción | `mixer` | Wire Stereo Pan (L — C — R) slider (copyWithTrackPan) & Master Output Meter into Advanced "Mezcla Pro" mode |
| [#1409](https://github.com/Nicolas11Leon/Tunner/issues/1409) | P1 | Producción | `media_vault` | Add Simple / Studio Pro mode to MediaVaultWorkspaceModal & declutter 14-item transport bar |
| [#1410](https://github.com/Nicolas11Leon/Tunner/issues/1410) | P1 | Producción | `media_vault` | Fix nested conflicting draggables in MediaVaultAssetPanel, expose vm.removeAsset (Delete) & add clear search button |
| [#1411](https://github.com/Nicolas11Leon/Tunner/issues/1411) | P1 | Producción | `media_vault` | Upgrade MediaVaultOverdubControls with real red REC badge, timer, visual count-in countdown, mic meter & calibration ... |
| [#1412](https://github.com/Nicolas11Leon/Tunner/issues/1412) | P1 | Producción | `media_vault` | Add visual clip fade ramps, gain/polarity badges, edge trim handles (vm.trimClip) & Undo/Redo to Timeline |
| [#1449](https://github.com/Nicolas11Leon/Tunner/issues/1449) | P1 | Producción | `instrument` | Mount the 6 orphaned Virtual Instrument Studios into a discoverable top-level "Instrumentos" experience & localize to... |
| [#1450](https://github.com/Nicolas11Leon/Tunner/issues/1450) | P1 | Producción | `instrument` | Unify 3 disconnected Instrument Catalogs (InstrumentSelectorModal, UniversalInstrumentSearchModal, GarageBandMultiIns... |
| [#1451](https://github.com/Nicolas11Leon/Tunner/issues/1451) | P1 | Producción | `instrument` | Add visual active-press highlights, note/fret labels, responsive heights & multi-touch to tactile instrument surfaces |
| [#1452](https://github.com/Nicolas11Leon/Tunner/issues/1452) | P1 | Producción | `instrument` | Fix UniversalMasterKeyboardWidget duplicate octave icons, QWERTY key hints & default NoOpAudioSynthesizerService trap |
| [#1514](https://github.com/Nicolas11Leon/Tunner/issues/1514) | P1 | Producción | `media_vault` | Excluir las pistas inaudibles de la validación que bloquea la mezcla |
| [#1515](https://github.com/Nicolas11Leon/Tunner/issues/1515) | P1 | Producción | `media_vault` | Impedir que un render antiguo sustituya la versión vigente de un clip |
| [#1518](https://github.com/Nicolas11Leon/Tunner/issues/1518) | P1 | Producción | `media_vault` | Respetar la duración de clips cortos y el rango de exportación |
| [#1519](https://github.com/Nicolas11Leon/Tunner/issues/1519) | P1 | Producción | `media_vault` | Alinear los marcadores CUE con la mezcla audible y resolver inicios simultáneos |
| [#1350](https://github.com/Nicolas11Leon/Tunner/issues/1350) | P2 | Producción | `audio_synthesizer` | Add Simple/Advanced split to InstrumentSoundFontSelectorModal (Family Picker vs. Custom .sf2 Bank Loader) |
| [#1351](https://github.com/Nicolas11Leon/Tunner/issues/1351) | P2 | Producción | `audio_synthesizer` | Add Simple/Advanced split & real per-track stem toggles to AudioMidiExportModal |
| [#1357](https://github.com/Nicolas11Leon/Tunner/issues/1357) | P2 | Producción | `mixer` | Wire "Exportar Mezcla Estéreo (WAV)" to MixerAudioRenderer with saved path & "Abrir carpeta" |
| [#1358](https://github.com/Nicolas11Leon/Tunner/issues/1358) | P2 | Producción | `mixer` | Widget & regression tests for unified StudioStemMixerModal (Simple/Pro toggle, >8 stems scroll, live reactivity, Pan ... |
| [#1416](https://github.com/Nicolas11Leon/Tunner/issues/1416) | P1 | Notación | `sheet_music` | Wire orphaned ScoreContinuousScrollView so users read continuous multi-measure scores instead of 1 measure at a time |
| [#1417](https://github.com/Nicolas11Leon/Tunner/issues/1417) | P1 | Notación | `sheet_music` | Give >= 75% viewport height to the SMuFL staff canvas in Simple Mode (eliminate 7-bar toolbar stack) |
| [#1418](https://github.com/Nicolas11Leon/Tunner/issues/1418) | P1 | Notación | `sheet_music` | Mount orphaned ScoreLoopDragBar directly above staff & fix blind Fijar A feedback + song-switch reset |
| [#1419](https://github.com/Nicolas11Leon/Tunner/issues/1419) | P1 | Notación | `sheet_music` | Add Pause/Resume, Return-to-Start, Speed % selector & prominent Score Audio toggle to Score Transport |
| [#1423](https://github.com/Nicolas11Leon/Tunner/issues/1423) | P1 | Notación | `score_editor` | Replace blind 72%-height ScoreEditorModal default with docked non-blocking ScoreQuickInputBar on the visible staff |
| [#1424](https://github.com/Nicolas11Leon/Tunner/issues/1424) | P1 | Notación | `score_editor` | Add explicit Voice (V1–V4) & Staff (Staff 1 / Staff 2) selectors in Advanced Score Editing |
| [#1425](https://github.com/Nicolas11Leon/Tunner/issues/1425) | P1 | Notación | `score_editor` | Fix ScoreEditorModal & CompositionCanvasToolbar bugs: duplicate octave/Undo icons, stuck _chordNotes, unsynced measur... |
| [#1426](https://github.com/Nicolas11Leon/Tunner/issues/1426) | P1 | Notación | `score_editor` | Unify all 3 fragmented Score Export UIs (ScoreEditorModal, StudioExportDialog, AudioMidiExportModal) into one Unified... |
| [#1437](https://github.com/Nicolas11Leon/Tunner/issues/1437) | P1 | Notación | `song_library` | Build Unified "Biblioteca de Obras" with Search bar, Origin Filter tabs (Mis Obras · Plantillas · Beats · Importar) &... |
| [#1439](https://github.com/Nicolas11Leon/Tunner/issues/1439) | P1 | Notación | `song_library` | Fix Minus-One tab auto-activation & keep staff visible during practice |
| [#1527](https://github.com/Nicolas11Leon/Tunner/issues/1527) | P1 | Notación | `sheet_music` | Sincronizar el bucle A–B con el transporte al volver a montar la partitura |
| [#1528](https://github.com/Nicolas11Leon/Tunner/issues/1528) | P1 | Notación | `sheet_music` | Evitar que el canal A muestre la nueva partitura sobre el PCM de la fuente anterior |
| [#1401](https://github.com/Nicolas11Leon/Tunner/issues/1401) | P1 | DJ | `dj_console` | Fix duplicate -/+ Pitch/Volume icons, remove redundant deck volume slider & add Master/Synced phase badges |
| [#1402](https://github.com/Nicolas11Leon/Tunner/issues/1402) | P1 | DJ | `dj_console` | Improve Deck Loading, Drag-and-Drop affordances & DjTrackLoaderContent preview/loading UX |
| [#1403](https://github.com/Nicolas11Leon/Tunner/issues/1403) | P1 | DJ | `dj_console` | Upgrade DjZoomableWaveform (click-to-seek + hot-cue markers) & display custom Hot Cue labels directly on DjHotCuePadGrid |
| [#1380](https://github.com/Nicolas11Leon/Tunner/issues/1380) | P1 | Práctica y aprendizaje | `acoustic_lab` | Add inline Iniciar / Detener Micrófono button, mic status & lastCaptureErrorMessage banner to HarmonicSpectrogramModal |
| [#1382](https://github.com/Nicolas11Leon/Tunner/issues/1382) | P1 | Práctica y aprendizaje | `acoustic_lab` | Build Simple "Carácter del Timbre" view with Brightness meter & Congelar (Freeze) snapshot button |
| [#1387](https://github.com/Nicolas11Leon/Tunner/issues/1387) | P1 | Práctica y aprendizaje | `chord_analyzer` | Build Simple Hero Chord view vs. Advanced tabbed Voicing / Chroma Radar / Live Harmonics |
| [#1393](https://github.com/Nicolas11Leon/Tunner/issues/1393) | P1 | Práctica y aprendizaje | `harmonic_tutor` | Move Mic + Guide Drone + Drone Volume Slider to a pinned top bar with capture error banner |
| [#1394](https://github.com/Nicolas11Leon/Tunner/issues/1394) | P1 | Práctica y aprendizaje | `harmonic_tutor` | Build Simple Guided Practice view (plain-language tuning cues + 2-step Chord/Interval setup) |
| [#1395](https://github.com/Nicolas11Leon/Tunner/issues/1395) | P1 | Práctica y aprendizaje | `harmonic_tutor` | Respect global TunerViewModel.referencePitch (remove hardcoded 440 Hz _standardRoots) & add Octave Selector |
| [#1468](https://github.com/Nicolas11Leon/Tunner/issues/1468) | P1 | Práctica y aprendizaje | `ear_training` | Replace jarring initState() auto-play with clean 2-Tab Ear Trainer ([Intervalos] / [Acordes]) & Quick-Start Difficulty… |
| [#1469](https://github.com/Nicolas11Leon/Tunner/issues/1469) | P1 | Práctica y aprendizaje | `ear_training` | Add visual pitch lock-in progress ring to _isSungResponseMode so vocal answers never submit prematurely |
| [#1470](https://github.com/Nicolas11Leon/Tunner/issues/1470) | P1 | Práctica y aprendizaje | `ear_training` | Replace "Ebbinghaus" jargon, fix Correct/Incorrect identical icons & wrap Stat Row on narrow phones |
| [#1474](https://github.com/Nicolas11Leon/Tunner/issues/1474) | P1 | Práctica y aprendizaje | `exercise_generator` | Add 1-tap Smart Routines adapted to activeInstrument range + fix duplicate octave & CTA icons |
| [#1477](https://github.com/Nicolas11Leon/Tunner/issues/1477) | P1 | Práctica y aprendizaje | `pedagogy_profiles` | Fix LearnerProfileSelectorModal button above drag handle, style StudentProfilesDialog & simplify academic jargon |
| [#1478](https://github.com/Nicolas11Leon/Tunner/issues/1478) | P1 | Práctica y aprendizaje | `pedagogy_profiles` | Redesign PracticeReportModal (982 LOC -> split <= 700) into Simple scannable summary + Advanced 4D Telemetry & add Pr... |
| [#1479](https://github.com/Nicolas11Leon/Tunner/issues/1479) | P1 | Práctica y aprendizaje | `pedagogy_profiles` | Prefill active student in PedagogicalReportModal, add empty-session guard & Simple 1-click PDF summary export |
| [#1483](https://github.com/Nicolas11Leon/Tunner/issues/1483) | P1 | Práctica y aprendizaje | `pedagogy` | Create Unified "Centro de Aprendizaje" Hub consolidating Guided Lessons, Ear Training, Exercises, Motivation Streak, ... |
| [#1484](https://github.com/Nicolas11Leon/Tunner/issues/1484) | P1 | Práctica y aprendizaje | `pedagogy` | Surface SightReadingExerciseGenerator & VocalStabilityEvaluator with clean Simple/Advanced modals under lib/features/... |
| [#1372](https://github.com/Nicolas11Leon/Tunner/issues/1372) | P2 | Práctica y aprendizaje | `metronome` | Fix inline BPM −/+ icons in LearningPracticeWorkspaceView & add visible audio-drop BPM sync hint |
| [#1376](https://github.com/Nicolas11Leon/Tunner/issues/1376) | P2 | Práctica y aprendizaje | `drone` | Disable Balance Armónico when layers are OFF & show active A4 / Temperamento badge in Advanced Mode |
| [#1377](https://github.com/Nicolas11Leon/Tunner/issues/1377) | P2 | Práctica y aprendizaje | `drone` | Add gentle headphone/bleed notice when Drone & Mic Tuner run simultaneously |
| [#1466](https://github.com/Nicolas11Leon/Tunner/issues/1466) | P2 | Práctica y aprendizaje | `guided_lessons` | Bridge TaskQuickJumpModal (Cmd/Ctrl+J) with GuidedLessonsModal catalog & replace cryptic code-guessing hint |
| [#1378](https://github.com/Nicolas11Leon/Tunner/issues/1378) | P3 | Práctica y aprendizaje | `drone` | Fix Spanish copy typos (intonación, Calida, Organo, clinica) & checkmark icon |
| [#1278](https://github.com/Nicolas11Leon/Tunner/issues/1278) | P0 | Plataforma | `navigation` | Redesign HomeDashboardScreen (999 LOC -> split <= 700) into a clean task-first Spanish Hub |
| [#1293](https://github.com/Nicolas11Leon/Tunner/issues/1293) | P1 | Plataforma | `workspaces` | Eliminate duplicate nested WorkspaceSwitchBar & surface ProductionAcousticLabWorkspaceView cleanly |
| [#1294](https://github.com/Nicolas11Leon/Tunner/issues/1294) | P1 | Plataforma | `workspaces` | Declutter LearningPracticeWorkspaceView (924 LOC -> split <= 700): fix -/+ BPM icons, duplicate Mic CTAs & false stag... |
| [#1295](https://github.com/Nicolas11Leon/Tunner/issues/1295) | P1 | Plataforma | `workspaces` | Fix ProductionAcousticLabWorkspaceView (937 LOC -> split <= 700) contrast/overflow bugs & PolyphonicSynthModal live sync |
| [#1301](https://github.com/Nicolas11Leon/Tunner/issues/1301) | P1 | Plataforma | Archivos y terminal | Mount StudioKeyboardDndNavigator & StudioDropUndoToastBanner at app shell root |
| [#1302](https://github.com/Nicolas11Leon/Tunner/issues/1302) | P1 | Plataforma | Archivos y terminal | Upgrade DesktopFileDropRegion with clear full-canvas drop overlay, queuing & friendly errors |
| [#1303](https://github.com/Nicolas11Leon/Tunner/issues/1303) | P1 | Plataforma | Archivos y terminal | Create Simple "Mis Archivos" view vs. Advanced StudioVsCodeExplorerWidget & fix explorer bugs |
| [#1533](https://github.com/Nicolas11Leon/Tunner/issues/1533) | P1 | Plataforma | Integración continua | Validar una sesión sostenida sin red con captura, cambios de interfaz y recuperación |
| [#1276](https://github.com/Nicolas11Leon/Tunner/issues/1276) | P2 | Plataforma | Sistema de diseño | Wire StudioResourceStatusPill as opt-in Pro status bar telemetry & deduplicate StudioDragGhostPreview |
| [#1283](https://github.com/Nicolas11Leon/Tunner/issues/1283) | P2 | Plataforma | `navigation` | Unify StudioSettingsModal, StudioCustomizationsModal & StudioAutomationsModal into one tabbed Settings dialog |
| [#1296](https://github.com/Nicolas11Leon/Tunner/issues/1296) | P2 | Plataforma | `workspaces` | Lock StudioWorkspaceDockingContainer (792 LOC -> split <= 700) by default in Simple Mode & add "Desbloquear diseño" P... |
| [#1297](https://github.com/Nicolas11Leon/Tunner/issues/1297) | P2 | Plataforma | `workspaces` | Fix floating-panel gesture hijacking, mid-drag layout jump & 8-icon header clutter in StudioDockableWindowCard |
| [#1304](https://github.com/Nicolas11Leon/Tunner/issues/1304) | P2 | Plataforma | Archivos y terminal | Add inline validation & contrast-safe buttons to File System CRUD modals |
| [#1305](https://github.com/Nicolas11Leon/Tunner/issues/1305) | P2 | Plataforma | Archivos y terminal | Hide TunnerOsTerminalDrawer in Simple Mode & fix horizontal overflow + resizing in Advanced Mode |
| [#1285](https://github.com/Nicolas11Leon/Tunner/issues/1285) | P3 | Plataforma | `navigation` | Polish MainShellInspector typography & active reference-pitch highlight |
| [#1298](https://github.com/Nicolas11Leon/Tunner/issues/1298) | P3 | Plataforma | `workspaces` | Add accessibility, double-click reset & keyboard resize to StudioSplitterDivider |

<a id="fase-3"></a>

#### Fase 3: producción de primer nivel (44 issues)

| Issue | Prioridad | Carril | Módulo o área | Título |
|---|---|---|---|---|
| [#651](https://github.com/Nicolas11Leon/Tunner/issues/651) | P1 | Producción | `audio_synthesizer` | Validar y reducir artefactos WSOLA en el rango de tempo soportado |
| [#1457](https://github.com/Nicolas11Leon/Tunner/issues/1457) | P1 | Producción | `modular_rack` | Declutter ModularStudioRackView Simple Mode: collapse StudioSmartControlsMacroBar by default, hide raw IN/OUT badges ... |
| [#1458](https://github.com/Nicolas11Leon/Tunner/issues/1458) | P1 | Producción | `modular_rack` | Trim RackUnitCard 8-icon header into clean Power · Expand · ⋮ menu & fix duplicate icons in MultitaskMasterConsoleWidget |
| [#1459](https://github.com/Nicolas11Leon/Tunner/issues/1459) | P1 | Producción | `modular_rack` | Mount orphaned CatenaryPatchCableLayer visual cables & ModuleDspCpuBadge in Rack Advanced Mode |
| [#1532](https://github.com/Nicolas11Leon/Tunner/issues/1532) | P1 | Producción | `practice_recorder` | Medir latencia de retorno y alineación real de tomas por dispositivo |
| [#1321](https://github.com/Nicolas11Leon/Tunner/issues/1321) | P2 | Producción | `practice_recorder` | Fix SpectralComparatorModal empty state (< 2 takes), stuck _auditioningTakeId & tap-to-seek |
| [#1329](https://github.com/Nicolas11Leon/Tunner/issues/1329) | P2 | Producción | `vocal_autotune` | Add 1-tap "Usar tonalidad de la canción" / Auto-Detect Key & unify Solfège/International labels |
| [#1330](https://github.com/Nicolas11Leon/Tunner/issues/1330) | P2 | Producción | `vocal_autotune` | Guard "Alinear Partitura (Melodyne Snap)" when no score is loaded & move into Advanced tab |
| [#1343](https://github.com/Nicolas11Leon/Tunner/issues/1343) | P2 | Producción | Canales | Fix wrong channel/plug icons, micro 18x18 touch targets & 7.5 px text |
| [#1344](https://github.com/Nicolas11Leon/Tunner/issues/1344) | P2 | Producción | Canales | Clarify & bridge Modular Channel Patchbay with MatrixRoutingPanel (Audio → Matriz de Buses) |
| [#1413](https://github.com/Nicolas11Leon/Tunner/issues/1413) | P2 | Producción | `media_vault` | Add desktop keyboard shortcuts (Space, Delete, S, Ctrl+Z, +/-) & shortcut tooltip overlay to MediaVaultWorkspaceModal |
| [#1414](https://github.com/Nicolas11Leon/Tunner/issues/1414) | P2 | Producción | `media_vault` | Mount orphaned VaultAbMixComparator (A/B LUFS mix comparison) inside Media Vault Advanced Mode |
| [#1453](https://github.com/Nicolas11Leon/Tunner/issues/1453) | P2 | Producción | `instrument` | Add Audition button, Reset-to-Default & Simple/Advanced split to InstrumentCustomizationModal |
| [#1454](https://github.com/Nicolas11Leon/Tunner/issues/1454) | P2 | Producción | `instrument` | Wire SmartInstrumentBadge interactive props (autoSwitchEnabled, onToggleAutoSwitch, onOpenSelector) |
| [#1460](https://github.com/Nicolas11Leon/Tunner/issues/1460) | P2 | Producción | `modular_rack` | Mount orphaned AdsrEnvelopeModule & OscilloscopeXyPainter as first-class Advanced Rack Units |
| [#1461](https://github.com/Nicolas11Leon/Tunner/issues/1461) | P2 | Producción | `modular_rack` | Widget & reactivity tests for ModularStudioRackView Simple/Pro toggle & live StudioPatchbayModal port updates |
| [#1516](https://github.com/Nicolas11Leon/Tunner/issues/1516) | P2 | Producción | `media_vault` | Hacer previsible el final de una grabación sobre la línea de tiempo |
| [#1445](https://github.com/Nicolas11Leon/Tunner/issues/1445) | P1 | Notación | `transcription` | Upgrade Simple Live Transcription pill with live mic meter, captured Note/Measure counter & permission error state |
| [#1446](https://github.com/Nicolas11Leon/Tunner/issues/1446) | P1 | Notación | `transcription` | Create dedicated TranscriptionSettingsModal in lib/features/transcription/presentation/ exposing Polyphonic mode, Tra... |
| [#1420](https://github.com/Nicolas11Leon/Tunner/issues/1420) | P2 | Notación | `sheet_music` | Wire orphaned SynchronizedTablatureStrip, ScoreChordSymbolStrip, ScoreLyricsStrip & SlurTieBezierPainter as toggleabl... |
| [#1421](https://github.com/Nicolas11Leon/Tunner/issues/1421) | P2 | Notación | `sheet_music` | Mount orphaned ScorePrintPreviewModal (paper size & rastral scaling) before PDF print/export in Advanced Mode |
| [#1428](https://github.com/Nicolas11Leon/Tunner/issues/1428) | P2 | Notación | `score_editor` | Expose visual Beat/Subdivision grid & MeasureRhythmValidation inspector in Advanced Score Editor |
| [#1433](https://github.com/Nicolas11Leon/Tunner/issues/1433) | P2 | Notación | `universal_importer` | Add format selector (Auto / MusicXML / ABC / Tunner DSL) to Advanced Paste-Text importer |
| [#1434](https://github.com/Nicolas11Leon/Tunner/issues/1434) | P2 | Notación | `universal_importer` | Add note/measure context & visual preview to OmrReviewDialog |
| [#1440](https://github.com/Nicolas11Leon/Tunner/issues/1440) | P2 | Notación | `song_library` | Place DSL composer, Ensemble/Particella builder & Multi-Select batch drag cleanly inside Advanced Mode |
| [#1441](https://github.com/Nicolas11Leon/Tunner/issues/1441) | P2 | Notación | `song_library` | Fix _StudioNewScoreDialog identical -/+ BPM icons & polish StudioSaveAsDialog / StudioNewTuningPresetDialog |
| [#1524](https://github.com/Nicolas11Leon/Tunner/issues/1524) | P1 | DJ | `dj_console` | Conectar MIDI Learn de la consola al puerto MIDI real de la plataforma |
| [#1526](https://github.com/Nicolas11Leon/Tunner/issues/1526) | P1 | DJ | `dj_console` | Medir el aislamiento de la salida Cue dedicada durante una transición real |
| [#1404](https://github.com/Nicolas11Leon/Tunner/issues/1404) | P2 | DJ | `dj_console` | Build Unified "Controladores y Atajos" Modal (Keymap Visualizer + Editor + Real MIDI Learn + opt-in Gamepad test) |
| [#1405](https://github.com/Nicolas11Leon/Tunner/issues/1405) | P2 | DJ | `dj_console` | Style DjLoopRollControls (ROLL) & fix DjVisualMappingOverlay icons |
| [#1366](https://github.com/Nicolas11Leon/Tunner/issues/1366) | P2 | Práctica y aprendizaje | `tuner` | Wire orphaned InteractiveFretboardWidget, VocalVibratoPracticeCard & MicrotonalScaleModal into Pro Tuner mode |
| [#1383](https://github.com/Nicolas11Leon/Tunner/issues/1383) | P2 | Práctica y aprendizaje | `acoustic_lab` | Build Advanced "Análisis Espectral Pro" drawer (dB vs % scale, Centroid Hz, THD %, Reference Tone & Spectral Comparat... |
| [#1389](https://github.com/Nicolas11Leon/Tunner/issues/1389) | P2 | Práctica y aprendizaje | `chord_analyzer` | Consolidate PolyphonicLiveVoicingModal (which lacks close/mic controls) into in-place Advanced tab |
| [#1390](https://github.com/Nicolas11Leon/Tunner/issues/1390) | P2 | Práctica y aprendizaje | `chord_analyzer` | Unify Spanish/International note naming across ChordAnalyzerModal, ChordRadarWidget & MultiToneVoicingWidget |
| [#1396](https://github.com/Nicolas11Leon/Tunner/issues/1396) | P2 | Práctica y aprendizaje | `harmonic_tutor` | Place Comparar 12-TET vs. JI, Integer Ratios (5/4, 7/4) & Physics Breakdown inside Advanced drawer |
| [#1471](https://github.com/Nicolas11Leon/Tunner/issues/1471) | P2 | Práctica y aprendizaje | `ear_training` | Expose full EarTrainingConfig (custom interval matrix, ascending/descending/harmonic, JI vs. 12-TET, Blind Mode, Ebbi... |
| [#1475](https://github.com/Nicolas11Leon/Tunner/issues/1475) | P2 | Práctica y aprendizaje | `exercise_generator` | Add inline mini-preview / audio audition & custom routine saving in Advanced Mode |
| [#1480](https://github.com/Nicolas11Leon/Tunner/issues/1480) | P2 | Práctica y aprendizaje | `pedagogy_profiles` | Expose custom microtonal tolerance slider (±3c–±30c) & classroom roster export in Profiles Advanced Mode |
| [#1481](https://github.com/Nicolas11Leon/Tunner/issues/1481) | P2 | Práctica y aprendizaje | `pedagogy_profiles` | End-to-end pedagogy flow tests (Profile switch → Guided Lesson / Practice → PracticeReportModal → PedagogicalReportMo... |
| [#1485](https://github.com/Nicolas11Leon/Tunner/issues/1485) | P2 | Práctica y aprendizaje | `pedagogy` | Surface CallAndResponseImprovisationEngine & MelodicRhythmicDictationEvaluator interactive practice cards |
| [#1486](https://github.com/Nicolas11Leon/Tunner/issues/1486) | P2 | Práctica y aprendizaje | `pedagogy` | Surface ExoticModesScaleLibrary browser & EtudeMultitrackStemMixer inside Pedagogy Advanced Mode |
| [#1311](https://github.com/Nicolas11Leon/Tunner/issues/1311) | P2 | Plataforma | `customization` | Fix ThemeEditorDialog contrast luminance bug, narrow-screen sizing & swatch accessibility |
| [#1312](https://github.com/Nicolas11Leon/Tunner/issues/1312) | P2 | Plataforma | `customization` | Move custom color editor & JSON Import/Export behind expandable "Personalizar y Compartir" Advanced drawer |
| [#1306](https://github.com/Nicolas11Leon/Tunner/issues/1306) | P3 | Plataforma | Archivos y terminal | Mount StudioDslTerminalPanelWidget as Advanced CLI tab & fix error coloring + unsaved overwrite guard |

<a id="fase-4"></a>

#### Fase 4: la IA produce por MCP (1 issue)

| Issue | Prioridad | Carril | Módulo o área | Título |
|---|---|---|---|---|
| [#1447](https://github.com/Nicolas11Leon/Tunner/issues/1447) | P2 | Notación | `transcription` | Surface UncertainTranscriptionSpan confidence highlights on the staff for 1-tap post-transcription cleanup |

### 4.4 Épicas y backlogs que se conservan

[#1269](https://github.com/Nicolas11Leon/Tunner/issues/1269), [#1270](https://github.com/Nicolas11Leon/Tunner/issues/1270), [#1277](https://github.com/Nicolas11Leon/Tunner/issues/1277), [#1286](https://github.com/Nicolas11Leon/Tunner/issues/1286), [#1292](https://github.com/Nicolas11Leon/Tunner/issues/1292), [#1300](https://github.com/Nicolas11Leon/Tunner/issues/1300), [#1307](https://github.com/Nicolas11Leon/Tunner/issues/1307), [#1313](https://github.com/Nicolas11Leon/Tunner/issues/1313), [#1322](https://github.com/Nicolas11Leon/Tunner/issues/1322), [#1331](https://github.com/Nicolas11Leon/Tunner/issues/1331), [#1339](https://github.com/Nicolas11Leon/Tunner/issues/1339), [#1345](https://github.com/Nicolas11Leon/Tunner/issues/1345), [#1352](https://github.com/Nicolas11Leon/Tunner/issues/1352), [#1359](https://github.com/Nicolas11Leon/Tunner/issues/1359), [#1367](https://github.com/Nicolas11Leon/Tunner/issues/1367), [#1373](https://github.com/Nicolas11Leon/Tunner/issues/1373), [#1379](https://github.com/Nicolas11Leon/Tunner/issues/1379), [#1385](https://github.com/Nicolas11Leon/Tunner/issues/1385), [#1391](https://github.com/Nicolas11Leon/Tunner/issues/1391), [#1397](https://github.com/Nicolas11Leon/Tunner/issues/1397), [#1406](https://github.com/Nicolas11Leon/Tunner/issues/1406), [#1415](https://github.com/Nicolas11Leon/Tunner/issues/1415), [#1422](https://github.com/Nicolas11Leon/Tunner/issues/1422), [#1429](https://github.com/Nicolas11Leon/Tunner/issues/1429), [#1435](https://github.com/Nicolas11Leon/Tunner/issues/1435), [#1442](https://github.com/Nicolas11Leon/Tunner/issues/1442), [#1448](https://github.com/Nicolas11Leon/Tunner/issues/1448), [#1455](https://github.com/Nicolas11Leon/Tunner/issues/1455), [#1462](https://github.com/Nicolas11Leon/Tunner/issues/1462), [#1467](https://github.com/Nicolas11Leon/Tunner/issues/1467), [#1472](https://github.com/Nicolas11Leon/Tunner/issues/1472), [#1476](https://github.com/Nicolas11Leon/Tunner/issues/1476), [#1482](https://github.com/Nicolas11Leon/Tunner/issues/1482), [#1500](https://github.com/Nicolas11Leon/Tunner/issues/1500), [#1501](https://github.com/Nicolas11Leon/Tunner/issues/1501), [#1502](https://github.com/Nicolas11Leon/Tunner/issues/1502), [#1503](https://github.com/Nicolas11Leon/Tunner/issues/1503), [#1504](https://github.com/Nicolas11Leon/Tunner/issues/1504), [#1505](https://github.com/Nicolas11Leon/Tunner/issues/1505), [#1506](https://github.com/Nicolas11Leon/Tunner/issues/1506).

---

## 5. Qué se publicó en GitHub

El mantenedor aprobó la publicación el 27 de diciembre de 2026, y ese día se hizo lo siguiente:

1. Se crearon seis hitos: [fase 0](https://github.com/Nicolas11Leon/Tunner/milestone/20), [fase 1](https://github.com/Nicolas11Leon/Tunner/milestone/21), [fase 2](https://github.com/Nicolas11Leon/Tunner/milestone/22), [fase 3](https://github.com/Nicolas11Leon/Tunner/milestone/23), [fase 4](https://github.com/Nicolas11Leon/Tunner/milestone/24), [fase 5](https://github.com/Nicolas11Leon/Tunner/milestone/25).
2. Se crearon cinco etiquetas de carril: `carril:produccion`, `carril:notacion`, `carril:dj`, `carril:practica` y `carril:plataforma`.
3. Se crearon el issue maestro [#1535](https://github.com/Nicolas11Leon/Tunner/issues/1535), 10 épicas ([#1536](https://github.com/Nicolas11Leon/Tunner/issues/1536) a [#1545](https://github.com/Nicolas11Leon/Tunner/issues/1545)) y 87 issues ([#1546](https://github.com/Nicolas11Leon/Tunner/issues/1546) a [#1632](https://github.com/Nicolas11Leon/Tunner/issues/1632)), enlazados como subissues y con el texto de la sección 3.
4. Los 202 issues que ya estaban abiertos recibieron su hito y su carril. [#651](https://github.com/Nicolas11Leon/Tunner/issues/651) tenía el hito «E02», que se sustituyó por el de su fase.
5. Los 39 issues de la sección 4.2 recibieron un comentario con el cambio de enfoque.
6. Se corrigió el título de cinco issues que quedó cortado al crearlos: [#1324](https://github.com/Nicolas11Leon/Tunner/issues/1324), [#1327](https://github.com/Nicolas11Leon/Tunner/issues/1327), [#1398](https://github.com/Nicolas11Leon/Tunner/issues/1398), [#1409](https://github.com/Nicolas11Leon/Tunner/issues/1409) y [#1468](https://github.com/Nicolas11Leon/Tunner/issues/1468).

El 28 de diciembre, también con su aprobación, se añadieron tres issues a la fase 0. Salieron al arreglar las pruebas que tenían `qa` en rojo: [#1638](https://github.com/Nicolas11Leon/Tunner/issues/1638) (EST-088), [#1639](https://github.com/Nicolas11Leon/Tunner/issues/1639) (EST-089) y [#1640](https://github.com/Nicolas11Leon/Tunner/issues/1640) (EST-090).

No se cerró ni se borró ningún issue. Los 11 de la sección 4.1 se cierran después de comprobarlos en la app.

Desde entonces, el estado de cada issue se consulta en GitHub. Este documento conserva el orden y los criterios acordados.
