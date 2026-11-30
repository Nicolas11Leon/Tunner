# Backlog — Auditoría v2 (Épicas e Historias de Usuario)

## Metadatos del Documento

- **ID del Documento:** `DOC-BACKLOG-2026-002`
- **Título Oficial:** `Backlog de remediación de DOC-AUDIT-2026-002`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-11-29`
- **Última Modificación:** `2026-11-29`
- **Fase Asociada:** `Global / Auditoría v2`
- **Autor / Revisor Principal:** `Nicolas Leon / Claude`
- **Plan:** [PLAN-GLOBAL-AUDIT2-2026-001](plan_audit_v2_master_stability_truth_and_mcp_composer.md) · **Auditoría:** [DOC-AUDIT-2026-002](../05_audits/2026-11-29_auditoria_forense_integral_v2.md)

---

## 1. Convenciones

- **Épica** = fase del plan (P0–P8), issue con label `epic` y milestone `A2-Pn`.
- **Historia (US)** = `A2-US-<fase>.<n>`, labels `user-story`, `audit-v2`, `a2-Pn` y severidad `S0`–`S3`; sub-issue de su épica.
- **Una US = un PR.** Rama `audit2/pN/us-<código>-<slug>`, título `A2-US-<código>: <título>`, descripción con `Closes #<issue>`.
- Estado de todos los PR: **pendiente, no iniciado**.
- Total: **9 épicas**, **82 historias**.

---

## 2. Épica P0 — [#290](https://github.com/Nicolas11Leon/Tunner/issues/290) Red de Seguridad: tests de verdad acústica/musical, CI multiplataforma y seguridad de datos

**Objetivo:** Que la suite detecte la verdad acústica y musical (no solo estructura) y cerrar los riesgos que pueden dañar datos del usuario o su sistema de archivos. Prerrequisito de todas las demás épicas.

**Gate:** `grep FLUTTER_TEST lib/` vacío; CI en matriz ubuntu/windows/macos con e2e MCP real; escape por symlink bloqueado por test; escritura atómica verificada con kill a mitad de escritura.

| US | Issue | Sev | Historia | PR asignado (rama) | Depende de |
|---|---|---|---|---|---|
| A2-US-0.1 | [#299](https://github.com/Nicolas11Leon/Tunner/issues/299) | S1 | Eliminar ramas FLUTTER_TEST del código de producción | `audit2/p0/us-0-1-eliminar-ramas-flutter-test-del-codigo` | — |
| A2-US-0.2 | [#300](https://github.com/Nicolas11Leon/Tunner/issues/300) | S1 | Corpus de verdad acústica con aserciones en cents | `audit2/p0/us-0-2-corpus-de-verdad-acustica-con-aserciones` | — |
| A2-US-0.3 | [#301](https://github.com/Nicolas11Leon/Tunner/issues/301) | S1 | Corpus de ida y vuelta MusicXML/MIDI/ABC con validación XSD | `audit2/p0/us-0-3-corpus-de-ida-y-vuelta-musicxml` | — |
| A2-US-0.4 | [#302](https://github.com/Nicolas11Leon/Tunner/issues/302) | S1 | CI multiplataforma con builds, formato y umbral de cobertura | `audit2/p0/us-0-4-ci-multiplataforma-con-builds-formato-y` | — |
| A2-US-0.5 | [#303](https://github.com/Nicolas11Leon/Tunner/issues/303) | S2 | E2E real del servidor MCP y ejecución de integration_test en CI | `audit2/p0/us-0-5-e2e-real-del-servidor-mcp-y` | #302 |
| A2-US-0.6 | [#304](https://github.com/Nicolas11Leon/Tunner/issues/304) | S2 | Test de arquitectura basado en grafo de imports | `audit2/p0/us-0-6-test-de-arquitectura-basado-en-grafo` | — |
| A2-US-0.7 | [#305](https://github.com/Nicolas11Leon/Tunner/issues/305) | S0 | MCP: workspace obligatorio y WorkspacePathGuard único con resolución de symlinks | `audit2/p0/us-0-7-mcp-workspace-obligatorio-y-workspacepathguard-unico` | — |
| A2-US-0.8 | [#306](https://github.com/Nicolas11Leon/Tunner/issues/306) | S1 | Carga segura de la librería nativa solo desde el bundle | `audit2/p0/us-0-8-carga-segura-de-la-libreria-nativa` | — |
| A2-US-0.9 | [#307](https://github.com/Nicolas11Leon/Tunner/issues/307) | S1 | Escritura atómica, cuarentena de settings corruptos y papelera | `audit2/p0/us-0-9-escritura-atomica-cuarentena-de-settings-corruptos` | — |
| A2-US-0.10 | [#308](https://github.com/Nicolas11Leon/Tunner/issues/308) | S1 | Límites de descompresión, confinamiento de rutas y topes de lectura | `audit2/p0/us-0-10-limites-de-descompresion-confinamiento-de-rutas` | — |
| A2-US-0.11 | [#309](https://github.com/Nicolas11Leon/Tunner/issues/309) | S3 | Analizador en modo strict | `audit2/p0/us-0-11-analizador-en-modo-strict` | — |


## 3. Épica P1 — [#291](https://github.com/Nicolas11Leon/Tunner/issues/291) Estabilidad y Rendimiento: cero lag, DSP fuera del hilo UI, captura robusta

**Objetivo:** Eliminar el jank global causado por notificaciones a frecuencia de audio, tickers en pestañas ocultas y DSP en el isolate de UI; robustecer la captura y el servidor MCP.

**Gate:** ≤ 1 build del shell por segundo de audio; DevTools sin frames > 16 ms durante 60 s con analizador de acordes activo; 0 errores de octava en el corpus; ping MCP < 50 ms con render en curso.

| US | Issue | Sev | Historia | PR asignado (rama) | Depende de |
|---|---|---|---|---|---|
| A2-US-1.1 | [#310](https://github.com/Nicolas11Leon/Tunner/issues/310) | S0 | AcousticTelemetryBus: sacar notifyListeners de los callbacks de audio | `audit2/p1/us-1-1-acoustictelemetrybus-sacar-notifylisteners-de-los-callbacks` | #300 |
| A2-US-1.2 | [#311](https://github.com/Nicolas11Leon/Tunner/issues/311) | S0 | MainAppShell: suscripciones selectivas, shortcuts estáticos y bind único | `audit2/p1/us-1-2-mainappshell-suscripciones-selectivas-shortcuts-estaticos-y` | #310 |
| A2-US-1.3 | [#312](https://github.com/Nicolas11Leon/Tunner/issues/312) | S2 | Migrar los watch del VM completo a select en modales y pantallas | `audit2/p1/us-1-3-migrar-los-watch-del-vm-completo` | #310 |
| A2-US-1.4 | [#313](https://github.com/Nicolas11Leon/Tunner/issues/313) | S0 | Pestañas ocultas inertes y animaciones bajo demanda | `audit2/p1/us-1-4-pestanas-ocultas-inertes-y-animaciones-bajo` | — |
| A2-US-1.5 | [#314](https://github.com/Nicolas11Leon/Tunner/issues/314) | S0 | Análisis de acordes y croma dentro del isolate DSP con ventana ≥ 4096 | `audit2/p1/us-1-5-analisis-de-acordes-y-croma-dentro` | #300 |
| A2-US-1.6 | [#315](https://github.com/Nicolas11Leon/Tunner/issues/315) | S1 | Partitura con capa estática cacheada y overlay dinámico | `audit2/p1/us-1-6-partitura-con-capa-estatica-cacheada-y` | — |
| A2-US-1.7 | [#316](https://github.com/Nicolas11Leon/Tunner/issues/316) | S1 | Cómputo pesado a Isolate: PDF, unzip, SF2, comparador espectral y timeline | `audit2/p1/us-1-7-computo-pesado-a-isolate-pdf-unzip` | — |
| A2-US-1.8 | [#317](https://github.com/Nicolas11Leon/Tunner/issues/317) | S2 | Captura robusta: permisos, errores de isolate y timeouts | `audit2/p1/us-1-8-captura-robusta-permisos-errores-de-isolate` | — |
| A2-US-1.9 | [#318](https://github.com/Nicolas11Leon/Tunner/issues/318) | S2 | Pipeline de captura sin copias y con sample rate efectivo | `audit2/p1/us-1-9-pipeline-de-captura-sin-copias-y` | — |
| A2-US-1.10 | [#319](https://github.com/Nicolas11Leon/Tunner/issues/319) | S1 | Error de octava en A7–C8 y extremos del rango | `audit2/p1/us-1-10-error-de-octava-en-a7c8-y` | #300 |
| A2-US-1.11 | [#320](https://github.com/Nicolas11Leon/Tunner/issues/320) | S3 | Temperamentos y constantes DSP documentadas | `audit2/p1/us-1-11-temperamentos-y-constantes-dsp-documentadas` | — |
| A2-US-1.12 | [#321](https://github.com/Nicolas11Leon/Tunner/issues/321) | S1 | NSDF por FFT, ventana adaptativa y spike de latencia por plataforma | `audit2/p1/us-1-12-nsdf-por-fft-ventana-adaptativa-y` | #318 |
| A2-US-1.13 | [#322](https://github.com/Nicolas11Leon/Tunner/issues/322) | S1 | MCP concurrente, cancelable y con topes de recursos | `audit2/p1/us-1-13-mcp-concurrente-cancelable-y-con-topes` | #303 |
| A2-US-1.14 | [#323](https://github.com/Nicolas11Leon/Tunner/issues/323) | S1 | Ciclo de vida del DJ y de dependencias inyectadas | `audit2/p1/us-1-14-ciclo-de-vida-del-dj-y` | — |
| A2-US-1.15 | [#324](https://github.com/Nicolas11Leon/Tunner/issues/324) | S1 | Guardas de fallos alcanzables y apertura de .tunner por magic bytes | `audit2/p1/us-1-15-guardas-de-fallos-alcanzables-y-apertura` | — |


## 4. Épica P2 — [#292](https://github.com/Nicolas11Leon/Tunner/issues/292) Verdad: cero placebo y cero datos inventados

**Objetivo:** Toda función cuya UI afirma algo que no hace se conecta de verdad o se oculta/etiqueta como no disponible. Ningún dato sintético presentado como real.

**Gate:** Inventario de funciones de UI con cada una marcada como real u oculta; ninguna simulada.

| US | Issue | Sev | Historia | PR asignado (rama) | Depende de |
|---|---|---|---|---|---|
| A2-US-2.1 | [#325](https://github.com/Nicolas11Leon/Tunner/issues/325) | S1 | Ajustes de motor DSP, FPS y precisión conectados u ocultos | `audit2/p2/us-2-1-ajustes-de-motor-dsp-fps-y` | #321 |
| A2-US-2.2 | [#326](https://github.com/Nicolas11Leon/Tunner/issues/326) | S2 | Telemetría real del shell y retiro de "Comprobar Actualizaciones" | `audit2/p2/us-2-2-telemetria-real-del-shell-y-retiro` | — |
| A2-US-2.3 | [#327](https://github.com/Nicolas11Leon/Tunner/issues/327) | S1 | DJ con datos reales: decodificación, BPM y waveform verdaderos | `audit2/p2/us-2-3-dj-con-datos-reales-decodificacion-bpm` | — |
| A2-US-2.4 | [#328](https://github.com/Nicolas11Leon/Tunner/issues/328) | S1 | Etiquetar u ocultar funciones sin motor real | `audit2/p2/us-2-4-etiquetar-u-ocultar-funciones-sin-motor` | — |
| A2-US-2.5 | [#329](https://github.com/Nicolas11Leon/Tunner/issues/329) | S2 | MCP headless veraz: sin datos fabricados ni falsos éxitos | `audit2/p2/us-2-5-mcp-headless-veraz-sin-datos-fabricados` | — |
| A2-US-2.6 | [#330](https://github.com/Nicolas11Leon/Tunner/issues/330) | S2 | Documentación veraz con métricas generadas | `audit2/p2/us-2-6-documentacion-veraz-con-metricas-generadas` | — |


## 5. Épica P3 — [#293](https://github.com/Nicolas11Leon/Tunner/issues/293) Núcleo de Teoría Musical: altura deletreada, intervalos, tonalidades, acordes y tiempo PPQ 960

**Objetivo:** Crear el núcleo de dominio puro que hoy no existe (TH-01..03) y migrar los consumidores. Bloqueante del MCP-compositor.

**Gate:** Deletreo correcto en 30 tonalidades × 7 modos; transposición correcta de 8 instrumentos transpositores; ≥ 95 % del corpus de acordes.

| US | Issue | Sev | Historia | PR asignado (rama) | Depende de |
|---|---|---|---|---|---|
| A2-US-3.1 | [#331](https://github.com/Nicolas11Leon/Tunner/issues/331) | S0 | SpelledPitch y conversor canónico único nota↔MIDI↔frecuencia | `audit2/p3/us-3-1-spelledpitch-y-conversor-canonico-unico-notamidifrecuencia` | #301 |
| A2-US-3.2 | [#332](https://github.com/Nicolas11Leon/Tunner/issues/332) | S0 | Interval, Key con modos y Scale con deletreo diatónico | `audit2/p3/us-3-2-interval-key-con-modos-y-scale` | #331 |
| A2-US-3.3 | [#333](https://github.com/Nicolas11Leon/Tunner/issues/333) | S0 | ChordSymbol, parser de cifrado y números romanos | `audit2/p3/us-3-3-chordsymbol-parser-de-cifrado-y-numeros` | #332 |
| A2-US-3.4 | [#334](https://github.com/Nicolas11Leon/Tunner/issues/334) | S0 | Tiempo PPQ 960: duraciones, tuplas, compases aditivos, tempo map y migrador | `audit2/p3/us-3-4-tiempo-ppq-960-duraciones-tuplas-compases` | #307 |
| A2-US-3.5 | [#335](https://github.com/Nicolas11Leon/Tunner/issues/335) | S1 | Modelo de canción completa: partes, notas expresivas, forma y cifrado | `audit2/p3/us-3-5-modelo-de-cancion-completa-partes-notas` | #333, #334 |
| A2-US-3.6 | [#336](https://github.com/Nicolas11Leon/Tunner/issues/336) | S1 | Escalas y ejercicios con deletreo diatónico y armadura | `audit2/p3/us-3-6-escalas-y-ejercicios-con-deletreo-diatonico` | #332 |
| A2-US-3.7 | [#337](https://github.com/Nicolas11Leon/Tunner/issues/337) | S1 | Reconocedor de acordes con vocabulario ampliado, bajo e inversiones | `audit2/p3/us-3-7-reconocedor-de-acordes-con-vocabulario-ampliado` | #333, #314 |
| A2-US-3.8 | [#338](https://github.com/Nicolas11Leon/Tunner/issues/338) | S1 | Transposición por intervalo, armaduras transpuestas y claves completas | `audit2/p3/us-3-8-transposicion-por-intervalo-armaduras-transpuestas-y` | #332 |
| A2-US-3.9 | [#339](https://github.com/Nicolas11Leon/Tunner/issues/339) | S1 | Reproducción de partitura con codec canónico y registro de voces | `audit2/p3/us-3-9-reproduccion-de-partitura-con-codec-canonico` | #331, #335 |
| A2-US-3.10 | [#340](https://github.com/Nicolas11Leon/Tunner/issues/340) | S2 | Descomponedor de canciones con octava por frase y armonía por grados | `audit2/p3/us-3-10-descomponedor-de-canciones-con-octava-por` | #333 |


## 6. Épica P4 — [#294](https://github.com/Nicolas11Leon/Tunner/issues/294) Motor de Audio Nativo y Estudio con Instrumentos Reales

**Objetivo:** Reemplazar `audioplayers` en rutas de tiempo real por un motor C (miniaudio) con grafo pull, secuenciador sample-accurate y SoundFont conforme (TinySoundFont + banco GM). Requiere decisiones D-1, D-2, D-3.

**Gate:** Jitter de metrónomo p99 ≤ 1 ms (loopback); 0 clicks en corpus de render; 128 programas GM + percusión en las 5 plataformas.

| US | Issue | Sev | Historia | PR asignado (rama) | Depende de |
|---|---|---|---|---|---|
| A2-US-4.1 | [#341](https://github.com/Nicolas11Leon/Tunner/issues/341) | S1 | Build nativo con Native Assets para las 5 plataformas | `audit2/p4/us-4-1-build-nativo-con-native-assets-para` | #302, #306 |
| A2-US-4.2 | [#342](https://github.com/Nicolas11Leon/Tunner/issues/342) | S0 | Motor de audio miniaudio con grafo pull, buses y limitador master | `audit2/p4/us-4-2-motor-de-audio-miniaudio-con-grafo` | #341 |
| A2-US-4.3 | [#343](https://github.com/Nicolas11Leon/Tunner/issues/343) | S1 | Secuenciador sample-accurate y metrónomo dentro del grafo | `audit2/p4/us-4-3-secuenciador-sample-accurate-y-metronomo-dentro` | #342, #334 |
| A2-US-4.4 | [#344](https://github.com/Nicolas11Leon/Tunner/issues/344) | S0 | TinySoundFont y banco GM con instrumentos reales | `audit2/p4/us-4-4-tinysoundfont-y-banco-gm-con-instrumentos` | #342 |
| A2-US-4.5 | [#345](https://github.com/Nicolas11Leon/Tunner/issues/345) | S1 | Banco procedural corregido sin clicks ni aliasing | `audit2/p4/us-4-5-banco-procedural-corregido-sin-clicks-ni` | #300 |
| A2-US-4.6 | [#346](https://github.com/Nicolas11Leon/Tunner/issues/346) | S1 | Render offline unificado con stems por parte real | `audit2/p4/us-4-6-render-offline-unificado-con-stems-por` | #344, #335 |
| A2-US-4.7 | [#347](https://github.com/Nicolas11Leon/Tunner/issues/347) | S1 | Retirar audioplayers de las rutas de tiempo real | `audit2/p4/us-4-7-retirar-audioplayers-de-las-rutas-de` | #342, #343 |
| A2-US-4.8 | [#348](https://github.com/Nicolas11Leon/Tunner/issues/348) | S1 | Efectos y DJ sobre el grafo de audio | `audit2/p4/us-4-8-efectos-y-dj-sobre-el-grafo` | #342 |
| A2-US-4.9 | [#349](https://github.com/Nicolas11Leon/Tunner/issues/349) | S1 | Grabación real: master, toma del usuario y mixdown del vault | `audit2/p4/us-4-9-grabacion-real-master-toma-del-usuario` | #342, #346 |


## 7. Épica P5 — [#295](https://github.com/Nicolas11Leon/Tunner/issues/295) Formatos de Intercambio y Notación Profesional

**Objetivo:** MusicXML/MIDI/ABC sin pérdida, motor de grabado correcto con tipografía SMuFL Bravura y DSL compilable a partitura.

**Gate:** Corpus de ida y vuelta al 100 % y MusicXML validado contra XSD 4.0.

| US | Issue | Sev | Historia | PR asignado (rama) | Depende de |
|---|---|---|---|---|---|
| A2-US-5.1 | [#350](https://github.com/Nicolas11Leon/Tunner/issues/350) | S1 | Importador MusicXML fiel: ortografía, transposición, tuplas y tempo | `audit2/p5/us-5-1-importador-musicxml-fiel-ortografia-transposicion-tuplas` | #334, #301 |
| A2-US-5.2 | [#351](https://github.com/Nicolas11Leon/Tunner/issues/351) | S1 | Exportador MusicXML válido contra XSD 4.0 | `audit2/p5/us-5-2-exportador-musicxml-valido-contra-xsd-4` | #335 |
| A2-US-5.3 | [#352](https://github.com/Nicolas11Leon/Tunner/issues/352) | S1 | Exportador MIDI estable con ligaduras, dinámica y tempo map | `audit2/p5/us-5-3-exportador-midi-estable-con-ligaduras-dinamica` | #335 |
| A2-US-5.4 | [#353](https://github.com/Nicolas11Leon/Tunner/issues/353) | S1 | Importador MIDI multipista con tempo map, percusión y tresillos | `audit2/p5/us-5-4-importador-midi-multipista-con-tempo-map` | #335 |
| A2-US-5.5 | [#354](https://github.com/Nicolas11Leon/Tunner/issues/354) | S1 | ABC con alteraciones por compás, armadura y grupos irregulares | `audit2/p5/us-5-5-abc-con-alteraciones-por-compas-armadura` | #334 |
| A2-US-5.6 | [#355](https://github.com/Nicolas11Leon/Tunner/issues/355) | S2 | Tipografía SMuFL con Bravura | `audit2/p5/us-5-6-tipografia-smufl-con-bravura` | — |
| A2-US-5.7 | [#356](https://github.com/Nicolas11Leon/Tunner/issues/356) | S1 | Motor de grabado: alteraciones, figuras, barras, plicas, ligaduras y voces | `audit2/p5/us-5-7-motor-de-grabado-alteraciones-figuras-barras` | #355, #335 |
| A2-US-5.8 | [#357](https://github.com/Nicolas11Leon/Tunner/issues/357) | S2 | OMR con detección de clave, armadura y compás | `audit2/p5/us-5-8-omr-con-deteccion-de-clave-armadura` | #334 |
| A2-US-5.9 | [#358](https://github.com/Nicolas11Leon/Tunner/issues/358) | S1 | DSL validado, ampliado y compilable a partitura | `audit2/p5/us-5-9-dsl-validado-ampliado-y-compilable-a` | #335 |


## 8. Épica P6 — [#296](https://github.com/Nicolas11Leon/Tunner/issues/296) MCP-Compositor: componer con fundamento vía agente y ejecutar en el estudio

**Objetivo:** Toolset de composición (~13 tools), sesión central multi-partitura, protocolo actualizado y reproducción en la app. Requiere P3, P4 y P5.

**Gate:** Escenario e2e: un agente crea 16 compases en Bb mayor (melodía, cifrado, armonización SATB, bajo, batería), los renderiza a MusicXML/MIDI/WAV estéreo con instrumentos GM y la app los reproduce; pasa `tunner_score_validate`.

| US | Issue | Sev | Historia | PR asignado (rama) | Depende de |
|---|---|---|---|---|---|
| A2-US-6.1 | [#359](https://github.com/Nicolas11Leon/Tunner/issues/359) | S1 | Paquetes Dart puros tunner_core y tunner_mcp | `audit2/p6/us-6-1-paquetes-dart-puros-tunner-core-y` | #331 |
| A2-US-6.2 | [#360](https://github.com/Nicolas11Leon/Tunner/issues/360) | S2 | Protocolo MCP actualizado: versión, structuredContent, schemas y ciclo de vida | `audit2/p6/us-6-2-protocolo-mcp-actualizado-version-structuredcontent-schemas` | #359 |
| A2-US-6.3 | [#361](https://github.com/Nicolas11Leon/Tunner/issues/361) | S2 | ScoreSession central multi-partitura con undo/redo único | `audit2/p6/us-6-3-scoresession-central-multi-partitura-con-undo` | #359 |
| A2-US-6.4 | [#362](https://github.com/Nicolas11Leon/Tunner/issues/362) | S1 | Validación estricta sin fallbacks silenciosos | `audit2/p6/us-6-4-validacion-estricta-sin-fallbacks-silenciosos` | #331, #360 |
| A2-US-6.5 | [#363](https://github.com/Nicolas11Leon/Tunner/issues/363) | S0 | Toolset de composición: proyecto, partes, notas y cifrado | `audit2/p6/us-6-5-toolset-de-composicion-proyecto-partes-notas` | #335, #361, #362 |
| A2-US-6.6 | [#364](https://github.com/Nicolas11Leon/Tunner/issues/364) | S1 | Armonización y generación de grooves | `audit2/p6/us-6-6-armonizacion-y-generacion-de-grooves` | #363, #333 |
| A2-US-6.7 | [#365](https://github.com/Nicolas11Leon/Tunner/issues/365) | S1 | Consulta, validación musical y render asíncrono con resource_link | `audit2/p6/us-6-7-consulta-validacion-musical-y-render-asincrono` | #363, #346 |
| A2-US-6.8 | [#366](https://github.com/Nicolas11Leon/Tunner/issues/366) | S1 | La app ejecuta la partitura: tunner_play/stop y sincronización con la GUI | `audit2/p6/us-6-8-la-app-ejecuta-la-partitura-tunner` | #343, #361 |
| A2-US-6.9 | [#367](https://github.com/Nicolas11Leon/Tunner/issues/367) | S2 | Prompts MCP de flujo compositivo | `audit2/p6/us-6-9-prompts-mcp-de-flujo-compositivo` | #364, #365 |


## 9. Épica P7 — [#297](https://github.com/Nicolas11Leon/Tunner/issues/297) Del Tarareo a la Partitura

**Objetivo:** Pipeline único de transcripción con onsets, f0 robusto, cuantización por onsets absolutos, estimación de tempo/tonalidad y confianza por nota.

**Gate:** Corpus de tarareo: F1 de onsets ≥ 0,9 y altura correcta ≥ 95 %.

| US | Issue | Sev | Historia | PR asignado (rama) | Depende de |
|---|---|---|---|---|---|
| A2-US-7.1 | [#368](https://github.com/Nicolas11Leon/Tunner/issues/368) | S1 | Detección de onsets y segmentación con re-articulación | `audit2/p7/us-7-1-deteccion-de-onsets-y-segmentacion-con` | #321 |
| A2-US-7.2 | [#369](https://github.com/Nicolas11Leon/Tunner/issues/369) | S1 | Cuantización por onsets absolutos sobre PPQ 960 con tresillos | `audit2/p7/us-7-2-cuantizacion-por-onsets-absolutos-sobre-ppq` | #334, #368 |
| A2-US-7.3 | [#370](https://github.com/Nicolas11Leon/Tunner/issues/370) | S1 | Transcripción de archivos largos en isolate con filtrado correcto | `audit2/p7/us-7-3-transcripcion-de-archivos-largos-en-isolate` | #368 |
| A2-US-7.4 | [#371](https://github.com/Nicolas11Leon/Tunner/issues/371) | S1 | Estimación de tempo y tonalidad con confianza por nota y tool MCP | `audit2/p7/us-7-4-estimacion-de-tempo-y-tonalidad-con` | #369, #363 |
| A2-US-7.5 | [#372](https://github.com/Nicolas11Leon/Tunner/issues/372) | S2 | TD-PSOLA sin subarmónicos para comparar voz y partitura | `audit2/p7/us-7-5-td-psola-sin-subarmonicos-para-comparar` | #300 |
| A2-US-7.6 | [#373](https://github.com/Nicolas11Leon/Tunner/issues/373) | S2 | Corpus de tarareo y gate de calidad | `audit2/p7/us-7-6-corpus-de-tarareo-y-gate-de` | #371 |


## 10. Épica P8 — [#298](https://github.com/Nicolas11Leon/Tunner/issues/298) Arquitectura y Deuda Técnica (continua desde P1)

**Objetivo:** Romper ciclos de dependencias, eliminar service locator y singletons, atomizar god classes, endurecer formatos y tests.

**Gate:** SCC de dominio = 0; ninguna clase > 700 LOC fuera de painters; test de arquitectura sin allowlist de deuda.

| US | Issue | Sev | Historia | PR asignado (rama) | Depende de |
|---|---|---|---|---|---|
| A2-US-8.1 | [#374](https://github.com/Nicolas11Leon/Tunner/issues/374) | S2 | Shared kernel core/music_domain y ruptura de ciclos de dependencias | `audit2/p8/us-8-1-shared-kernel-core-music-domain-y` | #304, #335 |
| A2-US-8.2 | [#375](https://github.com/Nicolas11Leon/Tunner/issues/375) | S2 | Eliminar service locator, singletons y fallbacks concretos | `audit2/p8/us-8-2-eliminar-service-locator-singletons-y-fallbacks` | #304 |
| A2-US-8.3 | [#376](https://github.com/Nicolas11Leon/Tunner/issues/376) | S3 | Infraestructura fuera del dominio | `audit2/p8/us-8-3-infraestructura-fuera-del-dominio` | — |
| A2-US-8.4 | [#377](https://github.com/Nicolas11Leon/Tunner/issues/377) | S2 | Atomizar god classes restantes (shell, workspace, DJ y módulos MCP) | `audit2/p8/us-8-4-atomizar-god-classes-restantes-shell-workspace` | #311 |
| A2-US-8.5 | [#378](https://github.com/Nicolas11Leon/Tunner/issues/378) | S2 | Formato de proyecto versionado y directorios de plataforma correctos | `audit2/p8/us-8-5-formato-de-proyecto-versionado-y-directorios` | #307 |
| A2-US-8.6 | [#379](https://github.com/Nicolas11Leon/Tunner/issues/379) | S2 | Tests de E/S crítica y tests de UI con aserciones de estado | `audit2/p8/us-8-6-tests-de-e-s-critica-y` | #299 |
| A2-US-8.7 | [#380](https://github.com/Nicolas11Leon/Tunner/issues/380) | S3 | Dependencias, higiene del repositorio y spikes pendientes | `audit2/p8/us-8-7-dependencias-higiene-del-repositorio-y-spikes` | — |

