# Plan QA-01: Cobertura LCOV de `core/` y `features/` al 90%

- **ID del Plan:** `PLAN-GLOBAL-QA01-2026-01`
- **Título de la Implementación:** Elevar la cobertura de líneas de `lib/core/` y `lib/features/` al 90%
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0325](../04_adrs/0325_qa01_coverage_scope.md), [ADR-0326](../04_adrs/0326_modular_rack_viewmodel_library_split.md)
- **Documento Funcional Base:** [Especificación QA-01](../03_technical_specifications/qa01_lcov_core_features_coverage.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Elevar la cobertura de líneas medida por LCOV en `lib/core/` y `lib/features/` desde una línea base local de `65.104/77.770 (83,71%)` hasta al menos 90%, agregando pruebas que ejecuten comportamiento real y casos de error en rutas de mayor riesgo. La línea base se obtuvo en `qa` con la suite completa: 4.039 pruebas aprobadas y 37 omitidas.

El incremento mínimo requerido con el denominador observado es de 4.889 líneas cubiertas. El CI debe medir explícitamente ambos árboles de código y no sustituir esta meta por el porcentaje de todo `lib/`.

### 1.1.1 Estado tras integrar PR #927

La primera tranche se integró en `qa` como `ec33c1c3aafe2213be193f13d27ac78ea7c2ec21`. La última suite completa previa a los casos recientes de binding/PCM terminó con `4.134` aprobados y `37` omitidos y midió `67.410/77.772 (86,68%)`; `lib/core/` reportó `15.970/18.425 (86,68%)` y `lib/features/`, `51.440/59.347 (86,68%)`. Las diez suites focales actuales pasan conjuntamente 54 tests y `flutter analyze --no-pub --no-fatal-infos` quedó limpio tras los dos fixes del rack. La suite global debe repetirse antes de integrar para actualizar el LCOV y verificar estas últimas rutas.

La suite completa repetida tras los fixes de binding/PCM y los casos de `TempoMap` terminó con `4.144` aprobados y `37` omitidos en 12:12; la salida fue 0 y todos los demás tests pasaron. El LCOV actual registra combinado `67.473/77.771 (86,76%)`, `lib/core/` `16.017/18.425 (86,93%)` y `lib/features/` `51.456/59.346 (86,71%)`; faltan 2.521 líneas cubiertas para llegar al 90% con el denominador observado. `flutter analyze --no-pub --no-fatal-infos` no encontró problemas. Las once suites focales QA-01 pasan 62 tests, incluido el nuevo lote de ocho escenarios de `TempoMap`. Después se añadió un test de widget de transporte y presets para `MultitaskMasterConsoleWidget`; su suite de cinco tests pasó completa. El último LCOV global todavía no incluye ese caso nuevo y debe repetirse tras completar más casos. No se ha cumplido todavía el gate de cobertura ni se ha abierto PR.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):**
  - Auditar archivos no cubiertos o parcialmente cubiertos en `lib/core/` y `lib/features/`.
  - Agregar pruebas unitarias, de integración o widget donde validen comportamiento observable, priorizando filesystem/packaging, persistencia, audio, importación de partituras y UI crítica.
  - Consolidar LCOV y hacer cumplir el umbral combinado del 90% para `core/` y `features/`.
  - Mantener intactos los límites arquitectónicos y evitar mocks que oculten los efectos que se validan.
  - Separar la implementación extensa del ViewModel del rack en unidades de biblioteca Dart por responsabilidad, sin cambiar su API ni el comportamiento observable, para cumplir el límite CI de 700 LOC por archivo fuente.
- **Excluido (Out-of-Scope):**
  - Inflar cobertura mediante exclusiones, líneas ejecutables ficticias, pruebas que solo invoquen getters o cambios de producción sin justificación.
  - Elevar a 90% módulos ajenos al objetivo (`lib/mcp/`, `lib/app/` u otros fuera de `core/` y `features/`).
  - Cambiar comportamiento funcional o añadir dependencias externas.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Se usa el Flutter estable fijado por el CI (`3.41.9`) y la versión de Dart incluida. No se incorporan dependencias de ejecución. `cross_file` se declara directamente en desarrollo para que los fakes de `PlatformFile` implementen su contrato `XFile` sin depender de exportaciones transitivas.
- **Riesgo Tecnológico:** No introduce FFI ni altera el hilo de audio. Las pruebas widget se mantienen deterministas y con superficies explícitas; los tests puros no requieren Flutter binding.
- **Medición:** Cobertura de líneas LCOV por `LF` y `LH`, con unión de shards por ruta y línea, limitada a fuentes bajo `lib/core/` y `lib/features/`.
- **Estructura:** El CI reportó `modular_rack_viewmodel.dart` con 1.495 LOC (límite 700), por lo que el análisis, cobertura y gate posterior se omitieron. ADR-0326 documenta su extracción a `part` files del mismo library; se conservan imports públicos, privacidad, clases y contratos.

La ejecución inicial de CI para PR #928 (run 1211) encontró `modular_rack_viewmodel.dart` con 1.495 LOC frente al máximo de 700. Se extrajeron señales, gestión de módulos y persistencia/proyectos a unidades privadas `part`, y la prueba ARCH-2 se actualizó para aceptar solo estas unidades documentadas. CI #1213 y el escaneo de secretos #235 terminaron completamente verdes; `flutter analyze --no-pub --no-fatal-infos` no reporta issues. La PR se fusionó a `qa` en `455d2b37edbc3d14762141e7538b576bcaab1c8f`. Suite completa local: 4.145 aprobados, 37 omitidos. LCOV: `67.498/77.774 = 86,7874%` combinando `lib/core/` y `lib/features/`; quedan aproximadamente 2.499 líneas ejecutables cubiertas para alcanzar el 90%. La PR completó una tranche; QA-01 continúa abierto.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Línea base y selección de huecos
- [x] Ejecutar la suite completa y registrar cobertura real por árbol y módulo.
- [x] Seleccionar grupos de archivos con mayor impacto y rutas críticas verificables.
- [x] No introducir exclusiones para lograr artificialmente el porcentaje.

Primer grupo priorizado según líneas no cubiertas: `studio_audio_channel.dart` (101, core), `main_shell_shortcuts.dart` (119, features) y `tuner_metronome_practice_controller.dart` (127, features). Se probarán transiciones, acciones y rutas de límite/error observables; no se cambiará producción salvo que una regresión reproducible lo justifique.

### Paso 2: Pruebas de comportamiento
- [ ] Agregar pruebas por lotes pequeños, con escenarios normales, límites y errores para los módulos priorizados.
- [ ] Mantener cada archivo de prueba enfocado y debajo del límite de 700 LOC.
- [ ] Verificar los deltas de cobertura de forma local después de cada lote.

Lote local en curso: `StudioAudioChannel` cubre transporte deshabilitado, formatos, eventos, loop, límites de volumen/velocidad y errores; los shortcuts cubren despacho y guardas de foco; el controlador del afinador cubre reconfiguración del metrónomo mientras reproduce, cambios de compás y avance temporizado de calentamiento; las acciones de archivo cubren resolución desde bytes/repositorio y conversión por formato. Seis suites focalizadas pasan conjuntamente. La medición consolidada une LCOV por ruta y línea; sus artefactos ignorados no forman parte de los cambios versionados.

Lote de modelos musicales completado: los tests cubren round-trip, defaults, enum desconocido, score anidado y copia inmutable. En la unión actual, `InstrumentPartEntity` y `SongForm` quedaron en 33/33 y 43/43 líneas, respectivamente. El lote DSL/docking cubre 17/17 líneas de `TunnerDslToken` y 10/10 de `StudioPanelDescriptor`, incluidas comparaciones por posición del token.

Siguiente lote: contratos de valor de `TunnerDslToken` y configuración inmutable de `StudioPanelDescriptor`; se cubrirán igualdad/hash/representación del token y defaults/reemplazo selectivo del descriptor.

Lote DSL/docking validado. El lote de `TunnerThemePalette` cubre conversión entre la paleta Flutter y su DTO puro, deserialización hexadecimal tolerante, copia completa y tokens de contraste; la unión focal actual ejecuta 175/175 líneas de `tunner_theme.dart`.

Lote `.tunner` completado: siete casos cubren upgrade y rollback de paquetes, conversión de ticks legacy/PPQ, mapas de tempo, entradas heterogéneas, valores límite, metadatos y paquetes sin score. `tunner_project_migrator.dart` queda en 100/100 líneas.

En `MultitaskMasterConsoleWidget`, un caso nuevo valida transiciones reales play/record/stop y carga del preset de calentamiento, incluyendo la ruta cuando el `TunerViewModel` no está montado. La suite existente del widget pasa cinco casos.

En `ModularRackViewModel`, los nuevos casos cubren telemetría espectral, exportación inválida y un nodo huérfano. El test confirmó que el nodo huérfano se marcaba activo; el getter ahora devuelve inactivo si el módulo no está montado y recorre la lista interna sin copiarla por cada señal. La suite completa terminó sin regresiones; aún quedan líneas de comportamiento del rack por cubrir.

Siguiente caso del rack: vincular y desvincular `TunerViewModel`, comprobar la sincronización inicial de afinación, propagación de calibración al bus y prevención de retroalimentación al cambiar la referencia A4.

La prueba encontró que el constructor preasignaba el tuner antes de invocar `bindTunerViewModel`, por lo que la guarda de identidad omitía registrar su listener. El constructor debe enlazar el argumento sin preasignarlo para asegurar que se ejecute el alta y la futura desvinculación.

Siguiente caso observable: emisión de cuadros PCM desde el motor de entrada tanto en difusión global como con una ruta punto a punto del patchbay, comprobando telemetría RMS y entrega al módulo destino.

Lote `TempoMap` completado: ocho pruebas cubren validación de eventos, normalización/duplicados, serialización tolerante, equivalencia de tempo por figura, integración de rampas y conversiones en límites no positivos/no finitos. Suite focal verde; la suite completa volvió a ejecutarse y el LCOV consolidado queda en 86,76%.

El primer caso adicional del rack reproduce un defecto de estado: un `StandardRackNode` huérfano heredaba `isPoweredOn` del módulo sintético usado para resolver sus puertos. La implementación se ajustará para que la ausencia del módulo implique inactividad; las rutas de puertos conservan su fallback para poder limpiar registros del bus.

### Paso 3: Gate reproducible
- [ ] Hacer que el analizador LCOV acepte de forma explícita los prefijos objetivo y rechace reportes vacíos/incompletos.
- [ ] Fusionar shards por `SF` y número de línea sin contar líneas dos veces.
- [ ] Configurar el gate de CI a 90% solo cuando la cobertura real alcance el objetivo; el PR no puede dejar la rama `qa` con un gate inalcanzable.

### Paso 4: Verificación y limpieza
- [ ] Ejecutar análisis estático y suite completa con LCOV.
- [ ] Confirmar cobertura combinada >=90%, cobertura por `core/` y `features/` reportada por separado, sin regresiones ni SCC nuevos.
- [ ] Revisar el CI completo en GitHub y corregir cualquier fallo antes del merge.

### Paso 5: Resolver el límite CI de tamaño de archivo
- [x] Extraer manejo de señales, ciclo de vida del rack y persistencia/proyectos a unidades `part` menores de 700 LOC, preservando API y comportamiento.
- [x] Verificar comportamiento del rack, señalbus, potencia y persistencia (22 tests) y ejecutar análisis estático limpio.
- [x] Revisar CI #1212: LOC y los jobs nativos/builds pasaron; el shard 2/4 detectó que ARCH-2 requiere registrar explícitamente los nuevos archivos `part`.
- [x] Añadir las cuatro unidades del rack a la allowlist explícita de ARCH-2 y conservar el rechazo de cualquier unidad no documentada.
- [x] Actualizar la PR, comprobar límite LOC, análisis, LCOV y suite completa; CI #1213 y secret scan #235 pasaron y la PR quedó integrada en `qa`.

### Paso 6: Profundizar evaluación y transiciones de práctica del afinador
- [x] Cubrir `TunerMetronomePracticeController`: Smart Wait tras count-in, evaluación de nota con ataque/sustain, informe manual y transiciones de tick.
- [x] Medir el foco en `lib/features/tuner/presentation/controllers/tuner_metronome_practice_controller.dart`: `301/365` líneas (`82,47%`) con la suite focal; la ejecución focal anterior marcaba `286/361` (`79,22%`). La cobertura global se volverá a medir con LCOV fusionado en CI.
- [ ] Ejecutar tests focales, análisis estático, LCOV consolidado y suite CI; fusionar esta tranche antes de abrir la siguiente.

Hallazgo confirmado con test de regresión basado en UC-09: la guarda de Smart Wait devolvía en el primer tick tras el count-in con `currentSubTick == -1`, por lo que la evaluación acústica permanecía inactiva y el reloj no podía reanudar. Se corrigió la inicialización/evaluación del tick retenido y se verifica la reanudación en la misma posición.

CI #1215 pasó todos los jobs para PR #929; cobertura global reportada: `75.766/88.155 (85,95%)` sobre `lib/`. La fusión consolidada `core/` + `features/` en su artefacto LCOV dio `67.566/77.778 (86,8703%)`; faltan 2.435 líneas cubiertas para 90%. La PR se integró en `qa` como `c7abc6e23468fdc44aa1cf65268768b31334a143`.

### Paso 7: Despacho de acciones de archivos del shell
- [x] Añadir interacciones visibles para apertura genérica, preset válido e inválido, partitura y blueprint DJ en `main_shell_file_actions.dart`; el mensaje genérico se verifica en el `SnackBar`.
- [x] Corregir el fixture del test: los avisos se encolaban y la aserción del genérico se ejecutaba después de otros avisos; ejecutar primero esa interacción valida la presentación real sin cambiar producto.
- [x] Suite focal de navegación: 8 tests aprobados; `flutter analyze --no-pub --no-fatal-infos` sin issues; control LOC pasó (solo cambian tests y documentación). La cobertura focal aislada de `main_shell_file_actions.dart` es 89/279 (31,90%) y no sustituye la medición LCOV consolidada de CI.
- [x] LCOV consolidado de CI #1217: `main_shell_file_actions.dart` subió de 178/279 a 190/279 líneas (+12); `core/` + `features/` subió de 67.566/77.778 (86,8703%) a 67.575/77.778 (86,8819%), +9 líneas cubiertas. PR #930 se fusionó en `qa` como `f13d39dcaf2248b19a56c18c1c5e43db09659116`; los tests, análisis, builds y benchmarks pasaron. El job `Native C warnings (macos-latest / clang)` seguía en cola al fusionar; sus homólogos Ubuntu Clang/GCC y Windows MSVC pasaron.
- [ ] Continuar hasta 90% y fusionar cada tranche validada en `qa` antes de abrir la siguiente.

### Paso 8: Acciones musicales explícitas y comandos del shell
- [x] Cubrir BPM y pitch válidos y fuera de rango, el fallback observable del metrónomo, límites de navegación y callback de actualización de matriz.
- [x] Cubrir despacho de acción musical con bytes ausentes y afirmar el feedback visible; los flujos de apertura se cubrieron en el paso 7.
- [x] Suites focales de navegación: 10 tests aprobados; `flutter analyze --no-pub --no-fatal-infos` limpio; control LOC pasó. El LCOV focal de esta selección marca `main_shell_file_actions.dart` en 117/279 (41,94%); el impacto consolidado se medirá en CI.

### Paso 33: Layouts y acciones del cuerpo principal del shell
- [x] Cubrir guardado de workspace, navegación a rack y transiciones de grabación con callbacks de `MainShellBody`; suite focal 9/9, análisis limpio y archivo de test 386 LOC.
- [x] Medir en CI #1548: `main_shell_body.dart` 219/290 → 228/290 (+9); combinado 73.823/82.886 (89,0657%), +12 netas.
- [x] CI post-merge #1549 y secret scan #573 terminaron verdes; LCOV verificado: `main_shell_body.dart` 228/290, combinado 73.823/82.886 (89,0657%), 775 líneas pendientes.
- [ ] Mantener este objetivo y el issue #810 abiertos hasta que la cobertura combinada alcance 90%.

Especificación y plan de implementación: [DOC-QA01-2026-033](../03_technical_specifications/qa01_main_shell_body_coverage_33.md) y [PLAN-QA01-NAVIGATION-2026-033](plan_qa01_main_shell_body_coverage_33.md). El LCOV post-merge confirmado de CI #1547 reportó `lib/core/` 16.668/18.608 (89,5744%), `lib/features/` 57.143/64.278 (88,8998%) y combinado 73.811/82.886 (89,0512%). Tras integrar PR #1033 como `8bb370c7e9cab2c8f1bd7aa13ca8ca960306cc1e`, CI #1549 midió `main_shell_body.dart` 228/290 y 73.823/82.886 (89,0657%); todos sus jobs y el escaneo #573 pasaron.

### Paso 34: Acciones delegadas del ViewModel del afinador
- [x] Cubrir acciones públicas de calibración/entrada, timbre, SoundFont, motivación de práctica y seguridad de monitoreo; test focal 5/5 y 30 líneas nuevas del mixin ejecutadas.
- [x] Análisis sin issues, formato y diff limpios; archivo de test en 158 LOC.
- [x] CI #1550 reporta `tuner_vm_actions_mixin.dart` 314/384 → 344/384 (+30) y global 73.914/82.886 (89,1755%), +91 líneas netas respecto al LCOV post-merge #1549; 684 líneas pendientes.
- [x] CI #1551 y secret scan #575 completaron todos sus jobs, incluido macOS y DSP-05 AOT; PR #1034 se integró mediante squash en `qa` como `1d03ccc23702ce431b34b1d552ff754119ee4e67`.
- [x] CI post-merge #1552 y secret scan #576 terminaron verdes. LCOV: `core/` 16.665/18.608, `features/` 57.249/64.278, combinado 73.914/82.886 (89,1755%); `tuner_vm_actions_mixin.dart` 344/384. Quedan 684 líneas cubiertas para alcanzar 90%; #810 permanece abierta.

Especificación y plan: [DOC-QA01-2026-034](../03_technical_specifications/qa01_tuner_actions_mixin_coverage_34.md) y [PLAN-QA01-TUNER-2026-034](plan_qa01_tuner_actions_mixin_coverage_34.md). El punto de partida post-merge #1033 fue 73.823/82.886 (89,0657%). #810 sigue abierto.

### Paso 35: Entradas físicas del controlador DJ
- [x] Línea base CI #1550: `dj_vm_hardware_input_controller.dart` 246/316 (77,85%); combinado 73.914/82.886 (89,1755%), 684 líneas pendientes.
- [x] Especificación y plan redactados antes de añadir la suite.
- [x] Añadir 8 casos focales para alternancias, foco/teclas, modo aprendizaje y mapeo, loop roll, sampler PCM, automix, cue y acciones de deck.
- [x] Suite focal inicial 8/8; `flutter analyze --no-pub --no-fatal-infos` limpio; archivo actual de prueba 240 LOC. LCOV local aislado no se compara con el consolidado.
- [x] LCOV oficial del head inicial en CI #1553: controlador 275/316 (+29); `core/` + `features/` 73.955/82.886 (89,2250%), +41 netas y 643 líneas pendientes para 90%.
- [x] El test widget reprodujo que el atajo DJ seguía ejecutándose con un `TextField` enfocado; se corrigió la búsqueda del ancestro `EditableText` y la suite focal actual pasa 9/9.
- [x] CI del head corregido #1554 y secret scan #578 pasaron todos los jobs, incluidos build macOS, DSP-05 y shards; el artefacto oficial confirma `dj_vm_hardware_input_controller.dart` 275/316 y combinado 73.955/82.886 (89,2250%).
- [x] El test widget reprodujo y corrigió el despacho del atajo con un `TextField` enfocado; suite focal final 9/9, analyzer completo limpio, archivo de test 240 LOC.
- [x] PR #1035 integrada mediante squash en `qa` como `67914b9dce40a515a3f3951fb58ba905a5abe70`; secret scan post-merge #579 pasó. CI post-merge #1555 publicó LCOV idéntico: `core/` 16.668/18.608, `features/` 57.287/64.278, combinado 73.955/82.886 (89,2250%); el build macOS post-merge sigue en curso.
- [x] Restan 643 líneas cubiertas para alcanzar 74.598/82.886 (90%); #810 continúa abierta.

Especificación y plan: [DOC-QA01-2026-035](../03_technical_specifications/qa01_dj_hardware_input_coverage_35.md) y [PLAN-QA01-DJ-HARDWARE-2026-035](plan_qa01_dj_hardware_input_coverage_35.md). #810 permanece abierta hasta el 90%.

### Paso 36: Presets y ventanas flotantes del docking
- [x] Línea base oficial post-merge #1555: `studio_workspace_docking_container.dart` 304/372 (81,72%); combinado 73.955/82.886 (89,2250%), con 643 líneas pendientes.
- [x] Auditoría confirmó que las suites existentes cubren drag/drop y tabs; se evita duplicarlas y se cubren presets, preservación de panel omitido, reset, maximización/restauración y redimensionamiento flotante.
- [x] Especificación y plan redactados antes de añadir la suite.
- [x] Suite focal independiente de 180 LOC: 5/5; regresiones `studio_workspace_docking_slide_test.dart` y `studio_dock_layout_entity_test.dart`: 8/8; total 13/13.
- [x] LCOV focal aislado: 245/372; no se interpreta como delta global porque no incluye las demás suites. `flutter analyze --no-pub --no-fatal-infos`, formato y `git diff --check` limpios; sin cambio de producción.
- [x] CI #1558 y secret scan #583 pasaron todos los jobs, incluidos macOS, cuatro shards, DSP-05 y MCP AOT. LCOV oficial del PR: `studio_workspace_docking_container.dart` 304/372 → 311/372 (+7); `core/` + `features/` 73.955/82.886 → 73.960/82.886 (+5 netas, 89,2310%); restan 638 líneas para 90%.
- [ ] Integrar en `qa`, completar CI post-merge y registrar cobertura consolidada; #810 permanece abierta mientras el resultado sea menor al 90%.

Especificación y plan: [DOC-QA01-2026-036](../03_technical_specifications/qa01_studio_docking_container_coverage_36.md) y [PLAN-QA01-DOCKING-2026-036](plan_qa01_studio_docking_container_coverage_36.md).

### Paso 37: Handler de drag-and-drop del afinador
- [x] Baseline post-merge CI #1560 y secret scan #585: `tuner_score_drag_drop_handler.dart` 74/142; combinado `core/` + `features/` 73.960/82.886 (89,2310%), 638 líneas pendientes para 90%.
- [x] Especificación y plan redactados antes de añadir pruebas; sin cambios de producción.
- [x] Cubrir append vacío/no vacío, fuentes de bytes inline/workspace/gateway, lookup de paquetes, apertura y append de notación, audio comprimido, transcripción y fallos.
- [x] Suite focal 14/14; cobertura local del handler 118/142; análisis completo limpio; archivo 505 LOC; formato y `git diff --check` limpios.
- [x] CI #1561 y secret scan #586 pasaron todos los checks. LCOV oficial: handler 118/142 (+44), combinado 73.994/82.886 (+34 netas, 89,2729%); restan 604 líneas cubiertas para 90%.
- [x] PR #1038 integrada por squash en `qa` como `4aa0da42492cb8f59665e72ef087bf9dfb557598`; CI post-merge #1562 y secret scan #587 pasaron todos los jobs.
- [x] LCOV post-merge #1562: handler 118/142; `core/` + `features/` 74.005/82.886 (89,2853%), +45 frente a #1558; restan 593 líneas para el 90%. #810 continúa abierta.

Especificación y plan: [DOC-QA01-2026-037](../03_technical_specifications/qa01_tuner_score_drag_drop_coverage_37.md) y [PLAN-QA01-SCORE-DND-2026-037](plan_qa01_tuner_score_drag_drop_coverage_37.md).

### Paso 38: Sesión de perfiles de estudiante
- [x] Línea base LCOV post-merge #1562: `student_profile_session.dart` 35/94 (37,2%); combinado 74.005/82.886 (89,2853%), 593 líneas pendientes.
- [x] Auditar que no existe suite directa; hay solo un mock de la clase en una prueba de diálogo.
- [x] Redactar la especificación y el plan antes de añadir código de prueba.
- [x] Cubrir carga, restauración, persistencia, cambio/creación de perfil, migración de motivación y errores del store; suite focal 13/13 con 94/94 líneas locales y regresión 2/2.
- [x] CI #1563 y secret scan #588 pasaron todos los checks. LCOV oficial: `student_profile_session.dart` 35/94 → 94/94 (+59); `core/` + `features/` 74.005/82.886 → 74.066/82.886 (+61 netas, 89,3589%); restan 532 líneas para 90%.
- [x] PR #1039 integrada por squash como `9a2ea753841109e0023397554e4d320e002a40c6`; CI post-merge #1565 y secret scan #590 pasaron todos los checks, incluidos cuatro shards, análisis/cobertura, integración, MCP AOT, DSP y builds Android, Linux, macOS y Windows.
- [x] LCOV oficial post-merge #1565: `student_profile_session.dart` 94/94; `core/` + `features/` 74.066/82.886 (89,3589%), sin regresión respecto al LCOV del PR. #810 sigue abierta mientras no se alcance el 90%.

Especificación y plan: [DOC-QA01-2026-038](../03_technical_specifications/qa01_student_profile_session_coverage_38.md) y [PLAN-QA01-STUDENT-PROFILE-2026-038](plan_qa01_student_profile_session_coverage_38.md).

### Paso 39: Sesión pedagógica del afinador
- [x] Baseline LCOV oficial post-merge #1565: `tuner_pedagogy_session_controller.dart` 150/205; combinado 74.066/82.886 (89,3589%), 532 líneas pendientes.
- [x] Auditar controladores y suites; no existe suite directa para este controlador.
- [x] Especificación y plan redactados antes de modificar pruebas.
- [x] Suite focal 9/9 y regresión Ebbinghaus 2/2; LCOV focal aislado del controlador 127/205. Analyzer, formato y diff check limpios; 203 LOC.
- [x] PR #1040 integrada por squash como `9f1654d7ac034bae5f4399f974e05fc80dae28d2`; CI #1566 y secret scan #591 pasaron todos los checks, incluidos cuatro shards, análisis/cobertura, Sonar, integration, MCP AOT, DSP-05 y builds multiplataforma.
- [x] LCOV oficial de PR #1040: controlador `tuner_pedagogy_session_controller.dart` 150/205 → 175/205 (+25); combinado 74.066/82.886 → 74.105/82.886 (+39 netas, 89,4059%); restan 493 líneas para 90%.
- [x] CI post-merge #1568 y secret scan #593 pasaron todos los checks; LCOV post-merge: 74.099/82.886 (89,3987%), sin cambio frente al baseline anterior. Se observa una diferencia de seis líneas respecto al LCOV del PR #1040 en tres archivos sin relación con la tranche; se registra para seguimiento de la varianza del suite.
- [x] #810 sigue abierta, con 499 líneas pendientes para alcanzar 90%.

Especificación y plan: [DOC-QA01-2026-039](../03_technical_specifications/qa01_tuner_pedagogy_session_coverage_39.md) y [PLAN-QA01-TUNER-PEDAGOGY-2026-039](plan_qa01_tuner_pedagogy_session_coverage_39.md).

### Paso 40: Ticker y telemetría de la consola DJ
- [x] Baseline LCOV oficial PR #1040: `dj_vm_ticker_telemetry_controller.dart` 37/99; combinado 74.105/82.886 (89,4059%), 493 líneas pendientes.
- [x] Auditar suites y controlador; no existe suite directa.
- [x] Especificación y plan redactados antes de añadir pruebas.
- [x] Suite focal 6/6; cubre fase, visibilidad/disposición, persistencia, dos decks, tick inactivo y grabación desde buffer; LCOV focal 72/99. Analyzer/formato/diff limpios; 112 LOC.
- [x] PR #1041 integrada como `da7e53186e449e299329c621eeb4013c031bb181`; CI #1569 y secret scan #594 pasaron todos los checks, incluidos cuatro shards, builds, DSP-05, Sonar, integración y MCP AOT.
- [x] LCOV oficial del PR #1041: `dj_vm_ticker_telemetry_controller.dart` 37/99 → 77/99 (+40); combinado desde LCOV post-merge anterior 74.099/82.886 → 74.147/82.886 (+48 netas, 89,4566%).
- [x] CI post-merge #1570 y secret scan #595 pasaron todos los checks. LCOV post-merge: 74.143/82.886 (89,4518%); cuatro líneas menos que el artefacto del PR por variación de ejecución en el suite, sin fallos. Este valor fija el baseline de la tranche 41.

Especificación y plan: [DOC-QA01-2026-040](../03_technical_specifications/qa01_dj_ticker_telemetry_coverage_40.md) y [PLAN-QA01-DJ-TICKER-2026-040](plan_qa01_dj_ticker_telemetry_coverage_40.md).

### Paso 41: Editor de atajos de la consola DJ
- [x] Baseline LCOV oficial del PR #1041: `dj_keymap_editor_modal.dart` 108/171; combinado 74.147/82.886 (89,4566%), 451 líneas pendientes según el PR.
- [x] Revisar suite actual; cubre apertura y reset, pero no captura de teclas ni filtros de categoría de forma directa.
- [x] Especificación y plan redactados antes de añadir pruebas.
- [x] Añadir suite de cinco pruebas: filtros de categoría; `KeyUp` ignorado y `KeyDown` asignado; cancelación; nueva vinculación; fallback sin asignar y reset. Suite focal 5/5, regresión UI existente 8/8, analyzer limpio, formato y `git diff --check` limpios; archivo de prueba 147 LOC.
- [x] CI #1571 (intento 2; DSP-05 macOS pasó al repetir el benchmark) y secret scan #596 pasaron todos los checks. PR #1042 integrada por squash en `qa` como `b531afb54cfb0979a79a38230dff622543705682`; `dj_keymap_editor_modal.dart` 168/171; LCOV del PR 74.209/82.886 (89,5314%), +66 netas desde baseline post-merge #1041.
- [x] CI post-merge #1572 publicó LCOV `dj_keymap_editor_modal.dart` 168/171; combinado 74.205/82.886 (89,5266%), +62 netas frente al baseline 74.143/82.886 de #1570; quedan 393 líneas para 90%. Secret scan #597 pasó. El build macOS post-merge sigue en curso al iniciar la tranche 42.

Especificación y plan: [DOC-QA01-2026-041](../03_technical_specifications/qa01_dj_keymap_editor_coverage_41.md) y [PLAN-QA01-DJ-KEYMAP-2026-041](plan_qa01_dj_keymap_editor_coverage_41.md).
- [x] CI #1219 LCOV consolidado: `main_shell_file_actions.dart` pasó de 190/279 a 218/279 (+28); `core/` + `features/` pasó de 67.575/77.778 (86,8819%) a 67.606/77.778 (86,9218%), +31. PR #931 se fusionó en `qa` como `81acf5c7ea5746f482b57d9ca4927f5c7c5fe6ec`; suites, análisis, builds y pruebas de integración verdes. Benchmark DSP-05 macOS seguía en cola al fusionar; Ubuntu pasó.

### Paso 9: Sugerencias de comandos del shell
- [x] Construir sugerencias dentro del tema del estudio y ejecutar comandos seguros para navegación, BPM, calibración y callbacks maestros.
- [x] Verificar efectos sobre `TunerViewModel`, el índice de pestaña y callbacks inyectados sin invocar modales externos.
- [x] Suites focales de navegación: 10 tests aprobados; `flutter analyze --no-pub --no-fatal-infos` limpio; LOC pasó. Cobertura focal seleccionada de `main_shell_file_actions.dart`: 128/279 (45,88%).
- [x] CI #1221 LCOV consolidado: `main_shell_file_actions.dart` pasó de 218/279 a 220/279 (+2); `core/` + `features/` pasó de 67.606/77.778 (86,9218%) a 67.617/77.778 (86,9359%), +11. PR #932 se fusionó en `qa` como `43fc32d781435b2751a86294063066a0ee851bf2`; todos los checks, incluidos los benchmarks macOS, pasaron.

### Paso 10: Importación musical y feedback de errores
- [x] Cubrir transcripción válida/fallida, apertura de WAV con éxito/error y cargas explícitas en Deck A/B.
- [x] Corregir feedback falso: cuando el importador devuelve `null`, el shell informa el error; cuando transcribe correctamente, abre el descompositor de 4 stems desde la partitura activa.
- [x] Corregir el overflow horizontal de los selectores de duración usando `Wrap`; dividir el estado de 2.403 LOC en unidades `part` de 59–518 LOC sin cambiar la API pública.
- [x] Suites focales de navegación y decompositor: 23 tests aprobados; control de overflow `tester.takeException()` nulo. Análisis estático limpio tras el ajuste final de contexto; cada archivo fuente está entre 59 y 576 LOC.
- [x] Corregir el fallo ARCH-2 del shard 1/4: registrar las siete unidades `part` del descompositor en la allowlist explícita; el control sigue rechazando cualquier unidad no documentada.
- [ ] Repetir ARCH-2 y análisis estático, control LOC sobre el commit, medir LCOV consolidado de CI y fusionar en `qa` antes de abrir otra tranche.

### Paso 11: Despacho de apertura de archivos restantes del shell
- [x] Priorizar ramas restantes de `MainShellFileActions.handleOpenFile` y `resolveFileBytes`; suites existentes ya cubren proyecto restaurado/rechazado y transcodificación WAV.
- [x] Añadir pruebas para score desde bytes (éxito y fallo conservando paquete), preset JSON válido/inválido y blueprint DJ JSON válido/malformado, afirmando el estado observable del view model.
- [x] Cubrir lectura de bytes que lanza excepción; se devuelve `null` y el camino registra el aviso mediante el logger inyectado.
- [x] La selección focal combinada pasó 27 tests; `MainShellFileActions` quedó en 200/290 (68,97%) frente a 183/290 (63,10%) en el snapshot focal previo, +17 líneas ejecutadas. Análisis limpio, `git diff --check` y límite LOC verificados; la cifra consolidada de CI queda pendiente.
- [ ] Mantener la tranche enfocada en pruebas salvo que un caso revele un defecto de producto; documentar cualquier corrección antes de implementarla y conservar el límite LOC.
- [x] CI #934: shards, análisis, builds, integración Xvfb, MCP AOT y native C pasaron. Cobertura global de `lib/`: 75.867/88.170 (86,05%), +3 líneas cubiertas frente a 75.864/88.170; PR #934 se integró en `qa` como `e9af37b6a14006f5a2d59b84c87e2e80af10dd60`. DSP-05 macOS permaneció queued; su validación de ambas plataformas ya consta en CI #1133 de la issue #652.
- [ ] Continuar cobertura hasta 90% y fusionar cada tranche en `qa` antes de abrir la siguiente.

### Paso 12: Apertura de audio comprimido y perfil de instrumento
- [x] Verificar que `handleOpenFile` transcodifica un archivo comprimido a WAV antes de cargar Deck A y transcribir, preservando el nombre original del deck y registrando la partitura importada.
- [x] Verificar que abrir un perfil de rack aplica el perfil, instrumento y referencia A4 al `ModularRackViewModel` y propaga calibración al bus.
- [x] Suites focales combinadas: 30 tests aprobados; `MainShellFileActions` pasó de 200/290 (68,97%) a 234/290 (80,69%), +34 líneas en LCOV focal; análisis limpio, `git diff --check` y LOC revisados.
- [x] CI #935: suites, análisis, builds, integración y benchmarks DSP-05 Ubuntu/macOS pasaron; LCOV global `lib/` 75.875/88.170 (86,06%), +8 líneas frente a CI #934. PR #935 se integró en `qa` como `2cbc9dec0dd389df89eaf484cea74d98fbb40a57`; el warning nativo C macOS quedó en cola y sus checks Ubuntu/Windows pasaron.

### Paso 13: Fallos de apertura de audio en el shell
- [x] Cubrir apertura de WAV sin bytes legibles y verificar aviso de fallo sin navegar a Deck A.
- [x] Cubrir la transcodificación comprimida que devuelve `null`; el usuario ve error de transcripción, el último error representa el fallo real y no aparece el mensaje que afirma transcripción exitosa.
- [x] Suites focales combinadas: 32 tests aprobados; `MainShellFileActions` quedó en 239/290 (82,41%), +5 líneas ejecutadas frente al foco anterior; análisis limpio, LOC y formato verificados.
- [x] CI #936: shards, análisis, builds, integración Xvfb, MCP AOT y cobertura pasaron; LCOV global `lib/` 75.880/88.170 (86,06%), +5 líneas respecto de CI #935. PR #936 se integró en `qa` como `ea415da99b4a62322efcc82318e8f68630ac5235`; DSP-05 y warning C macOS quedaron en cola, con equivalentes Ubuntu/Windows verdes.

### Paso 14: Comandos y modales del shell
- [x] Cubrir comando terminal vacío, `help` y `clear`, verificando historial y visibilidad terminal.
- [x] Cubrir apertura por el controlador del shell de Command Palette y guía de atajos, comprobando el modal correcto.
- [x] Corregir el overflow horizontal de 119 px descubierto en el encabezado de la guía de atajos a 800×600; el título se adapta y `tester.takeException()` devuelve `null`.
- [x] Verificar breadcrumb y elemento activo en la pestaña activa, más el límite superior de índice de navegación.
- [x] Suites focales combinadas: 32 tests aprobados; `MainShellFileActions` subió de 239/290 (82,41%) a 274/290 (94,48%), +35 líneas cubiertas; análisis y LOC limpios.
- [x] CI #937: los 4 shards, análisis, builds, integración Xvfb, MCP AOT, native C y DSP-05 pasaron; LCOV global `lib/` 75.888/88.172 (86,07%), +8 líneas respecto de CI #936. PR #937 se integró en `qa` como `6efbc2ce838209ff5e3b8e8cf4b53a72335ecef6`.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `origin/qa` en `42c438e08e1a2315f7efeb666c2b8464e8d783f2`.
- **Mitigación Inmediata:** Revertir el commit del PR si las pruebas nuevas revelan regresiones o si el gate de cobertura no es reproducible en runners CI. No bajar el umbral a escondidas: ajustar la especificación y el issue con evidencia si el denominador cambia.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Cobertura de líneas combinada de `lib/core/` + `lib/features/` >=90% en el LCOV fusionado de CI.
- [ ] Reporte muestra cobertura total, por árbol y por archivo, incluyendo denominadores.
- [ ] Suite completa aprobada; `flutter analyze --no-fatal-infos` sin errores.
- [ ] Sin nuevas exclusiones de cobertura ni pruebas que solo ejerciten implementación trivial.
- [ ] Código y documentación cumplen `AGENTS.md`, archivos modificados <=700 LOC y cero SCC nuevos.
- [ ] PR único hacia `qa`, CI verde e issue #810 cerrado con evidencia.

### Paso 15: Interacciones restantes de RackUnitCard
- [x] Medición inicial de cuatro suites de rack: 20 tests pasaron; `RackUnitCard` quedó en 556/648 líneas ejecutables (85,80%). Se seleccionan ramas aún no observadas por la suite: cancelar rename, quitar desde la tarjeta, badge conectado y límites de ventana flotante.
- [x] Verificar límites de ventana flotante: al ampliar a 95% del ancho y 90% del alto, la posición se vuelve a limitar para mantener el panel dentro del viewport.
- [x] Dividir las subvistas en libraries `part` con extensiones privadas; ADR-0327. Archivos resultantes: 687, 448 y 583 LOC.
- [x] Añadir pruebas observables de cancelar rename, quitar módulo desde la tarjeta, abrir patchbay desde un puerto conectado y mover/redimensionar ventana; 23 tests focales pasan tras el refactor.
- [x] LCOV focal: 571/661 líneas (86,38%) en la library de RackUnitCard, +15 líneas ejecutadas frente a la medición inicial; `flutter analyze --no-pub --no-fatal-infos` limpio.
- [x] Diagnosticar fallo de CI ARCH-2 en shard 1: sus tres archivos nuevos `part` no estaban en la allowlist. Se añadió la deuda documentada por ADR-0327; ARCH-2 pasó localmente (3/3).
- [x] CI #938: ARCH-2, los 4 shards, análisis, builds, Xvfb, MCP AOT, native C y DSP-05 pasaron; LCOV global `lib/` 75.907/88.185 (86,08%), +19 líneas frente a CI #937. PR #938 se integró en `qa` como `50427cf3af39041f1ef407c57fe1d949481d6750`.

### Paso 16: Medición de cobertura OMR e importación PDF
- [x] Medir LCOV ejecutando 64 pruebas de OMR/PDF/MusicXML existentes. La medición focal encontró `pdf_graphics_tokenizer.dart` en 42/79 (53,2%) y `pdf_graphics_operators.dart` en 143/210 (68,1%); `PdfScoreParser` ya está en 81/82 (98,8%) y no requiere casos redundantes.
- [x] Cubrir mediante importación funcional comentarios, literales PDF con escapes/anidamiento, diccionarios, hexadecimales, arreglos, texto, matrices de texto, curvas Bézier, trazados cerrados y rutas sin `moveto` explícito; verificar que el score conserva compases y notas.
- [x] Añadir dos regresiones funcionales en `pdf_score_parser_test.dart`; las suites focales OMR/PDF/MusicXML pasan 66/66. LCOV focal: tokenizer 79/79 (100%) y operadores gráficos 210/210 (100%).
- [x] CI #939 pasó los 19 checks en el intento 4: cuatro shards, análisis, control LOC, builds Android/Linux, Xvfb, MCP AOT, Native C y DSP-05 Ubuntu/macOS. LCOV consolidado reportó `lib/` 76.005/88.185 (86,19%), +98 líneas frente a CI #938. La cobertura meta de `core/` + `features/` sigue por debajo del umbral de 90%; la issue permanece abierta.

### Paso 17: Ciclo de vida headless del Modular Rack
- [x] Cubrir el nodo headless con y sin módulo resuelto, recepción activa/inactiva, callback, puertos declarados y telemetría observable.
- [x] Cubrir operaciones públicas del controlador: ids automáticos, búsqueda/renombre/potencia/reordenamiento/eliminación, conexiones inválidas y broadcast.
- [x] Cubrir cambios de sesión/grabación, presets alternativos y restauración JSON legacy; probar el comportamiento observable sin aserciones sobre detalles privados.
- [x] Suite focal: 13 tests aprobados. LCOV focal de `modular_rack_headless_controller.dart`: 226/234 (96,58%), desde 138/234 (58,97%), +88 líneas. `flutter analyze --no-pub --no-fatal-infos` limpio; LOC y `git diff --check` verificados.
- [x] CI #940 aprobó los 16 checks: cuatro shards, análisis, LOC, builds Android/Linux, Xvfb, MCP AOT, Native C y DSP-05 Ubuntu/macOS. LCOV `core/` + `features/`: 67.896/77.808 (87,261%), +88 frente a CI #939; el controlador headless quedó en 229/234 (97,86%). PR #940 se fusionó en `qa` como `06815510875b48fe9077323ec88e57f5994471a`.

### Paso 18: Emisión bidireccional de señales del Modular Rack
- [x] Cubrir la emisión de pitch y reloj desde cambios observables del `TunerViewModel`, verificando el evento recibido por nodos conectados y evitando bucles de realimentación.
- [x] Cubrir los caminos de transporte, calibración, reloj, pitch y PCM de los nodos con pruebas por comportamiento público.
- [x] Crear una suite focal independiente de 471 LOC; los 6 tests pasaron. LCOV combinado con CI #940: `modular_rack_viewmodel_signals.dart` en 227/229 (99,13%), desde 128/229 (55,90%).
- [x] Suite focal y `flutter analyze --no-pub --no-fatal-infos` aprobados; `git diff --check` limpio. PR #941 se integró por squash en `qa` como `a032b4acea839b22aa54aa5f41d30ec5922a6158`; CI run #1242 aprobó los shards, análisis, builds, Xvfb, MCP AOT, Native C y DSP-05 Ubuntu/macOS. El benchmark macOS falló dos reintentos con métricas distintas (+CPU proceso y +p50 C) y pasó en el tercero; se registra como ruido no reproducible del gate, no como regresión del código de pruebas. LCOV `core/` + `features/`: 68.016/77.808 (87,415%), +120 líneas frente a CI #940; `modular_rack_viewmodel_signals.dart` quedó en 227/229 (99,13%).

### Paso 19: Contratos públicos del wrapper TinySoundFont FFI
- [x] Ampliar la cobertura de `tiny_soundfont_ffi.dart` desde 224/318 (70,44%) mediante resultados públicos del wrapper y el SoundFont fixture real; evitar asserts sobre miembros privados o duplicar casos ya cubiertos por la suite funcional existente.
- [x] Inspeccionar la suite y mapear los gaps a validación de carga/configuración, clonado offline, controles de nota/ganancia, buffers planar/interleaved, render y ciclo de vida. Las ramas nativas de error que no pueden provocarse con un SoundFont válido quedan excluidas de la tranche.
- [x] Añadir una suite focal independiente de 303 LOC; sus 6 tests pasan y `flutter analyze --no-pub --no-fatal-infos` no reporta issues. No se requirió modificar producción. LCOV combinado con CI #941: `tiny_soundfont_ffi.dart` sube de 224/318 (70,44%) a 299/318 (94,03%), +75 líneas cubiertas.
- [ ] Integrar un único PR en `qa` solo con CI verde; después actualizar el plan con LCOV consolidado para seleccionar la siguiente tranche.

### Paso 20: Acciones restantes de la consola maestra del Modular Rack
- [x] Cubrir mediante interacciones visibles los callbacks de selector de instrumento, teclado maestro, personalización, patchbay y proyecto. El teclado a 1280×900 reveló overflow de 203 px en cabecera y 61 px en selector de frases; se corrigieron con cabecera flexible/ellipsis y `DropdownButton.isExpanded`, y `tester.takeException()` confirma ausencia de excepciones de layout.
- [x] Cubrir éxito y cancelación del guardado, ruta vacía/error/success del diálogo de carga, cancelación/error/éxito del selector nativo mediante gateways y repositorio en memoria.
- [x] Suite independiente de 290 LOC; 12 tests combinados (3 nuevos y 9 existentes) aprobados; `flutter analyze --no-pub --no-fatal-infos` sin issues y `git diff --check` limpio. LCOV local combinado con CI #942: `multitask_master_console_widget.dart` 280/289 (96,89%), desde 197/289 (68,17%), +83 líneas; 9 restantes corresponden a caminos con `TunerViewModel` opcional.
- [ ] Integrar un único PR en `qa` tras CI verde y usar el LCOV consolidado para elegir la siguiente tranche.

### Paso 21: Explorador y comandos interactivos
- [x] Verificar las acciones del menú de carpetas, incluidas creación, cambio de nombre, movimiento y cancelación.
- [x] Verificar navegación, autocompletado, ayuda y ejecución del prompt por teclado.
- [ ] Medir LCOV focal, ejecutar análisis y publicar un PR parcial vinculado a QA-01. El cierre requiere el 90% global.

- [x] Dos pruebas focales aprobadas y análisis sin incidencias. Unión por línea con LCOV de CI #971: árbol de carpetas 75/150 a 146/150; prompt 240/304 a 294/304. La cobertura global requiere una nueva ejecución de los shards.

### Paso 22: Handlers MCP del Modular Rack

- [x] El LCOV consolidado de CI #1512 midió `modular_rack_handlers.dart` en 82/184 líneas (44,57%); se priorizan las ramas de eventos, errores de argumentos y persistencia de topología.
- [x] Añadir una suite aislada para ciclo de vida/patching, los cinco tipos de evento y rutas de exportación/restauración.
- [x] Regresión MCP focal: 11 tests pasan; analyzer limpio; LCOV focal 82/184 → 163/184 (+81); no se modificó producción.
- [x] CI #1517 LCOV por árbol: `core/` 16.668/18.608 (89,5744%), `features/` 56.697/64.276 (88,2087%), combinado 73.365/82.884 (88,5153%); handler 163/184 (88,59%). Restan 1.231 líneas para el 90% con el denominador actual.
- [ ] Integrar en `qa` solo con CI verde. #810 continúa abierto y requiere otra tranche.

### Paso 23: Atajos globales y DJ
- [x] Artefacto LCOV de CI #1518 midió `main_shell_shortcuts.dart` en 72/157 (45,86%); cobertura combinada `core/` + `features/`: 73.352/82.884 (88,4996%).
- [x] Añadir prueba focal de despacho y guardas para cada intent protegido; sin cambios de producción. Tres tests pasan, analyzer limpio; LCOV focal `main_shell_shortcuts.dart` sube 72/157 → 97/157 (+25).
- [x] CI #1520 pasó todos los checks; PR #1023 se integró en `qa` como `dbd7e7825f58a34ab4b7598aef2811136686b1cb`. LCOV combinado: 73.387/82.884 (88,5418%); `main_shell_shortcuts.dart` 97/157. #810 sigue abierto.

### Paso 24: Validaciones del wrapper Native PCM
- [x] CI #1520 deja `native_audio_engine_pcm.dart` en 204/297 (68,69%) y el LCOV combinado `core/` + `features/` en 73.387/82.884 (88,5418%); faltaban 1.209 líneas cubiertas.
- [x] Suite focal de 5 tests aprobada; analyzer limpio; unión por línea con CI #1520 sube `native_audio_engine_pcm.dart` 204/297 → 239/297 (+35), sin cambios de producción.
- [x] CI #1522 pasó todos los checks y PR #1024 se integró en `qa` como `da0c2d2cdf82b92c6732fa0593b445708831b6b5`.
- [x] LCOV consolidado `core/` + `features/`: 73.422/82.884 (88,584%); `native_audio_engine_pcm.dart` en 239/297 (80,47%).

### Paso 25: Rutas de presentación del reporte de práctica
- [x] LCOV de CI #1522 deja `practice_report_modal.dart` en 278/367 (75,75%).
- [x] Prueba focal de widget aprobada; analyzer y formato limpios. Unión por línea con CI #1522: `practice_report_modal.dart` 278/367 → 314/367 (+36; 85,56%), sin cambios de producción.
- [x] PR #1025 se integró en `qa` como `3f2d7d8ff6f734a89b4b7c92b404ef9213f6189d`; CI #1525 pasó tras corregir el formato. LCOV combinado `core/` + `features/`: 73.464/82.884 (88,6347%); faltan 1.132 líneas cubiertas para el 90%. `practice_report_modal.dart` quedó en 314/367 (85,56%).

### Paso 26: Acciones de herramientas y workspaces de TunerScreen
- [x] Cubrir con widgets los callbacks del toolbar Pro, las seis opciones del menú DSP, los accesos de Composition y Production y el descarte del banner de error de captura.
- [x] La interacción de calibración reveló y corrigió un overflow horizontal de 18 px en la cabecera de `MicrophoneCalibrationModal`; el título y subtítulo se adaptan al ancho disponible con ellipsis.
- [x] Suite independiente de 209 LOC y 4 pruebas aprobadas; las suites relacionadas pasan 14/14. `flutter analyze --no-pub` no reportó incidencias; formato y `git diff --check` limpios. `tuner_screen.dart` pasa de 482/573 a 532/573 (+50 líneas).
- [x] CI #1527 pasó todos los checks y secret scan #551 aprobó. El LCOV consolidado `core/` + `features/` reporta 73.536/82.886 (88,7194%); faltan 1.062 líneas para el 90%. `tuner_screen.dart` subió de 482/573 a 532/573 (+50).
- [x] Integrar el PR #1026 en `qa` como `73b49d1824686a72a45c7bc27215a48f507e8d1e`; CI #1528, secret scan #552 y CI post-merge pasaron.
- [x] Mantener #810 abierta: la cobertura consolidada permanece bajo el 90%.

### Paso 27: Transiciones A/B de Vocal AutoTune
- [x] CI #1527 identifica `vocal_autotune_modal.dart` en 392/471 líneas (83,23%), con 79 líneas pendientes.
- [x] Añadir transiciones A/B, salida de bypass por preset o slider, y actualización de preservación de formantes; sin cambios al motor DSP.
- [x] Suite focal 12/12; cobertura focal alineada con CI #1527: 392/471 → 402/471 (+10 líneas, 85,35%).
- [x] Análisis y formato final limpios; secret scan #554 aprobado.
- [x] Artefacto del PR CI #1530 reportó 73.540/82.886; el LCOV post-merge CI #1532 confirma 73.536/82.886 (88,7194%), línea base vigente con 1.062 líneas pendientes.
- [x] CI #1531 y secret scan #555 aprobaron todos los checks; PR #1027 integrado en `qa` como `982aa720b7718034b650314b2d8d23fd5ec4377f`.
- [x] CI post-merge #1532 y secret scan #556 aprobaron todos los checks; #810 continúa abierta.

### Paso 28: Importación local del selector de pistas DJ
- [x] LCOV post-merge CI #1532 identifica `dj_track_loader_modal.dart` en 62/133 líneas (46,62%; 71 pendientes); la cobertura combinada está en 73.536/82.886 (88,7194%).
- [x] La revisión detecta que los botones “Examinar archivo” y “Cargar” retornan callbacks sin invocarlos.
- [x] Corregir ambos despachos y cubrir importación WAV desde bytes y carga manual de ruta con gateway de prueba.
- [x] Suite de carga DJ 8/8 y regresiones de preescucha/repertorio 5/5; analyzer completo sin incidencias.
- [x] LCOV focal alineado con CI #1532: `dj_track_loader_modal.dart` 62/133 → unión de 104/133 (+42 líneas) y `dj_track_loader_content.dart` +2 líneas.
- [x] Artefacto oficial CI #1533: `core/` + `features/` = 73.584/82.886 (88,7774%); ganancia neta +48 líneas, faltan 1.014 para el 90%.
- [x] CI #1533 y secret scan #557 pasaron todos los jobs.
- [x] PR #1028 integrada mediante squash en `qa` como `fdc4a05015ea0f0f3d005d580da7c2787075a841`.
- [x] CI post-merge #1535 y secret scan #559 pasaron todos los jobs. LCOV consolidado vigente: `core/` 16.665/18.608 (89,5583%), `features/` 56.919/64.278 (88,5513%) y combinado 73.584/82.886 (88,7774%). La ganancia neta frente a #1532 fue +48 líneas; quedan 1.014 líneas cubiertas para 90%.
- [x] #810 sigue abierta hasta alcanzar el 90%.

### Paso 29: Controles del panel de deck de workstation DJ
- [x] LCOV post-merge CI #1535 identifica `dj_workstation_deck_panel.dart` en 170/253 líneas (67,19%, 83 pendientes).
- [x] Especificación técnica y plan de implementación redactados antes de añadir tests.
- [x] Tests widget en `DjStudioWorkstationView`: mute/restauración de volumen aislado por deck, reset de pitch, Sync, cancelación de Beatgrid y cuatro cargas rápidas; suite focal 5/5.
- [x] LCOV local del panel `dj_workstation_deck_panel.dart`: focal 220/253 y +54 líneas nuevas respecto a CI #1535.
- [x] CI PR #1029 consolidó `core/` 16.668/18.608 (89,5744%), `features/` 56.974/64.278 (88,6369%), combinado 73.642/82.886 (88,8473%). Ganancia neta +58; restan 956 líneas cubiertas para 90%. El panel queda en 224/253.
- [x] Shards, integración, análisis, builds y secret scan pasaron. DSP-05 macOS falló inicialmente por una variación de +35,5% en p50 comparando fuentes nativas idénticas; el rerun del job pasó.
- [x] `flutter analyze --no-pub --no-fatal-infos` limpio; formato limpio.
- [x] PR draft #1029 abierta contra `qa` y marcada lista para revisión.
- [x] PR #1029 integrada en `qa` mediante squash como `d025eb54cab9d34380cc68602ad8cc18f73b0629`; CI #1538 y secret scan #562 post-merge pasaron todos los checks.
- [x] El LCOV post-merge confirma `core/` 16.668/18.608 (89,5744%), `features/` 56.974/64.278 (88,6369%) y combinado 73.642/82.886 (88,8473%). Restan 956 líneas cubiertas para llegar al 90%; #810 permanece abierta.

### Paso 30: Acciones de la paleta universal de comandos
- [ ] Línea base LCOV post-merge #1538: `studio_command_catalog_builder.dart` 74/142 (52,1%); el combinado `core/` + `features/` está en 73.642/82.886 (88,8473%).
- [x] Especificación y plan redactados antes de añadir pruebas.
- [x] Añadir pruebas de comportamiento para transporte, BPM, grabación, navegación, calibración A4, persistencia y callbacks de interfaz; Tap Tempo abre y cierra correctamente; se cubren los caminos de éxito y fallo del feedback de guardado.
- [x] Suite focal nueva 4/4 y suite existente de paleta 2/2; analyzer limpio, formato limpio, diff limpio y 214 LOC. LCOV focal comparable: `studio_command_catalog_builder.dart` 70/140 → 99/140 (+29 líneas).
- [ ] Mantener producción sin cambios salvo que una prueba revele un defecto real y reproducible.
- [x] CI PR #1030 y secret scan pasaron todos los checks. Su LCOV oficial mide `core/` 16.668/18.608 (89,5744%), `features/` 57.005/64.278 (88,6851%), combinado 73.673/82.886 (88,8847%); +31 líneas netas, restan 925. `studio_command_catalog_builder.dart` queda en 100/140.
- [x] PR #1030 integrada por squash en `qa` como `67e5af49b55dbd9295ac1d0599cb50062ff30b0e`; CI post-merge #1541 y secret scan #565 pasaron.
- [x] LCOV post-merge confirmado: `core/` 16.668/18.608 (89,5744%), `features/` 57.005/64.278 (88,6851%), combinado 73.673/82.886 (88,8847%). Restan 925 líneas cubiertas; #810 sigue abierta.

### Paso 31: Carga FFI explícita del motor nativo
- [x] Línea base LCOV post-merge #1541: `native_audio_engine_bindings.dart` 154/226 (68,1%); el combinado `core/` + `features/` está en 73.673/82.886 (88,8847%).
- [x] La suite existente construye el binario nativo real y genera `build/native_assets/<platform>/native_assets.json`; la ruta explícita es verificable sin stubs ni hardware.
- [x] Especificación y plan completados antes de añadir el test.
- [x] Suite focal y regresiones relacionadas 15/15; análisis, formato y `git diff --check` limpios. LCOV local del binding: 219/226 (+65); siete líneas permanecen en fallos de creación y manejo de errores de enumeración.
- [x] PR #1031 pasó CI #1542 y secret scan #566. LCOV oficial: `native_audio_engine_bindings.dart` 219/226 (96,90%); combinado `core/` + `features/` 73.736/82.886 (88,9607%), +63 líneas; faltan 862 para 90%.
- [x] PR #1031 integrada por squash en `qa` como `bae1f3364772a708ed1d6051ada9e5e1fa33142c`; CI #1544 y secret scan #568 post-merge pasaron.
- [x] LCOV post-merge #1544: `core/` 16.668/18.608 (89,5744%), `features/` 57.070/64.278 (88,7862%), combinado 73.738/82.886 (88,9632%); el binding queda en 219/226 (96,9027%). Restan 860 líneas cubiertas; #810 sigue abierta.

### Paso 32: Casos límite del lowering MusicXML
- [x] Línea base LCOV post-merge #1544: `musicxml_score_lowering.dart` 217/287 (75,6%); combinado 73.738/82.886 (88,9632%), restan 860 líneas.
- [x] Especificación y plan redactados antes de tocar tests.
- [x] Cubrir fallbacks de score vacío, overrides por parte, asignación de tempo, tuplets y expansión de compases con aserciones XSD 4.0.
- [x] Suite focal XSD 13/13 y regresiones combinadas 20/20; LCOV local del lowerer 217/287 → 285/287 (+68); analyzer, formato y `git diff --check` limpios. Los dos misses restantes requieren `totalTicks` no positivo y tempo-map vacío, estados que la API pública normaliza y no expone.
- [x] CI PR #1545 y secret scan #569 aprobaron. LCOV oficial: `musicxml_score_lowering.dart` 285/287 (99,30%); `core/` + `features/` 73.808/82.886 (89,0476%), +70 netas; restan 790 líneas.
- [ ] Integrar PR, verificar CI post-merge y conservar #810 abierta hasta el 90%.

### Paso 42: Interacciones del espacio de composición
- [x] Baseline LCOV del PR #1042: `composition_workspace_controller.dart` 70/130; combinado 74.209/82.886 (89,5314%). Baseline post-merge #1572: combinado 74.205/82.886 (89,5266%), 393 líneas pendientes; el controlador permanecía en 70/130. Tras #1043, CI post-merge #1574 y secret scan #599 pasaron; LCOV oficial: controlador 121/130 (93,08%), combinado 74.257/82.886 (89,5893%), 341 líneas pendientes.
- [x] Auditar prueba existente: cubre únicamente comandos rápidos de compás/tempo.
- [x] Especificación y plan redactados antes de modificar pruebas.
- [x] Cubrir puntos del bucle A-B, escritura/silencio, selección/borrado y arrastre del lienzo; suite directa 5/5 y LCOV focal aislado 102/130 (+32 líneas), archivo 273 LOC.
- [x] CI #1573 y secret scan #598 aprobaron todos los checks; PR #1043 se integró en `qa` como `800ebe6f2234d63b307d4a6a3c2f48ad0ff7c9ef`. LCOV oficial del PR: controlador 121/130 (+51), combinado 74.256/82.886 (89,5881%), 342 líneas pendientes. CI post-merge #1574 y secret scan #599 pasaron todos los checks; LCOV oficial 74.257/82.886 (89,5893%), 341 líneas pendientes.

Especificación y plan: [DOC-QA01-2026-042](../03_technical_specifications/qa01_composition_workspace_controller_coverage_42.md) y [PLAN-QA01-COMPOSITION-WORKSPACE-2026-042](plan_qa01_composition_workspace_controller_coverage_42.md).

### Paso 43: Menús del shell de escritorio
- [x] Baseline LCOV del PR #1043: `studio_desktop_menus.dart` 103/163; combinado 74.256/82.886 (89,5881%), 342 líneas pendientes según artefacto del PR.
- [x] Auditar suites; no hay prueba directa de `StudioDesktopMenus`.
- [x] Especificación y plan redactados antes de modificar pruebas.
- [x] Suite focal 5/5: acciones de los cinco menús, toggles, navegación y About; `studio_desktop_menus.dart` 164/164 (100%) en LCOV aislado.
- [x] Reproducir y corregir overflow horizontal de la cabecera About mediante `Expanded`; el test verifica que `tester.takeException()` sea nulo.
- [x] `flutter analyze` sin issues, test 225 LOC, formato Dart y `git diff --check` limpios.
- [x] CI #1576 y secret scan #601 pasaron todos los checks. DSP-05 macOS falló inicialmente por C worker p50 +23,3% (+27 μs), mientras submit-to-snapshot mejoró 3,0% (-77 μs); sin cambios DSP, al repetir el benchmark pasó. LCOV oficial del PR: componente 164/164 (100%), combinado 74.316/82.887 (89,6594%), +59 líneas netas frente al baseline post-merge y 283 líneas pendientes para el 90%. PR #1044 se integró por squash en `qa` como `231ff1baa38d7f0c830672c45855326696433a5b`; CI post-merge #1588 y secret scan #613 pasaron todos los checks; LCOV oficial 74.317/82.887 (89,6606%), 282 líneas pendientes.

Especificación y plan: [DOC-QA01-2026-043](../03_technical_specifications/qa01_studio_desktop_menus_coverage_43.md) y [PLAN-QA01-DESKTOP-MENUS-2026-043](plan_qa01_studio_desktop_menus_coverage_43.md).

### Paso 44: Comportamiento del árbol de navegación principal
- [x] Baseline LCOV post-merge CI #1588: `main_shell_navigation_tree.dart` 175/239 (73,22%); combinado 74.317/82.887 (89,6606%), 282 líneas pendientes. Suites existentes cubren mapper y drag and drop con callback personalizado.
- [x] Leer plantillas canónicas y redactar especificación/plan antes de editar pruebas.
- [x] Cubrir drop predeterminado unitario/batch, no-op y nodos ausentes; verificar selección/navegación pública.
- [x] Suite focal 8/8; unión focal con el test DND existente cubre 187/239 (+12 respecto a la línea base oficial). Se corrigió el viewport reducido del test DND y se aisló `path_provider` con un directorio temporal; analyzer focal, formato y diff limpios.
- [x] PR #1055 pasó CI #1590 y secret scan #615, y se integró por squash en `qa` como `416cc97db82f31b333822afdb4c386b62c592abe`. LCOV del PR: 74.337/82.887 (89,6848%), +20 líneas netas; faltan 262.
- [x] CI post-merge #1591 y secret scan #616 pasaron todos los checks. LCOV oficial posmerge: combinado 74.337/82.887 (89,6848%), 262 líneas pendientes; `main_shell_navigation_tree.dart` permanece en 175/239 en la suite global porque los escenarios nuevos se incorporaron después de esta medición.

Especificación y plan: [DOC-QA01-2026-044](../03_technical_specifications/qa01_main_shell_navigation_tree_coverage_44.md) y [PLAN-QA01-NAVIGATION-TREE-2026-044](plan_qa01_main_shell_navigation_tree_coverage_44.md).

### Paso 45: Interacciones del modal Vocal AutoTune
- [x] Baseline oficial posmerge CI #1591: `vocal_autotune_modal.dart` 402/471 (85,35%); combinado `core/` + `features/` 74.337/82.887 (89,6848%), 262 líneas pendientes.
- [x] Leer plantillas canónicas y redactar especificación y plan antes de modificar la suite.
- [x] Ampliar la suite UI con presets Natural/Pop conservando raíz, selección de escala, sliders de retune/corrección/mezcla y cierre de la ruta modal. No se cambia producción ni DSP.
- [x] Suite focal 15/15; `vocal_autotune_modal.dart` 414/471 en LCOV focal (+12); análisis sin issues, formato y `git diff --check` limpios. Archivo de pruebas: 434 LOC.
- [x] CI posmerge #1591 terminó en verde (shards, análisis/cobertura, integración, builds, DSP nativo y MCP AOT; DSP-05 no aplica al posmerge); secret scan #616 aprobado.
- [x] CI del PR #1056 LCOV oficial: combinado 74.363/82.887 (89,7161%), +26 líneas netas y 236 pendientes; el modal queda en 424/471.
- [x] PR #1056 pasó CI #1593 y secret scan #618; LCOV oficial 74.363/82.887 (89,7161%), +26 netas y modal en 424/471. Integrada mediante squash en `qa` como `6f1e7975255aaec7ad2a008c247f793de62849ed`.
- [x] CI posmerge #1594 y secret scan #619 pasaron. LCOV oficial: `core/` + `features/` 74.357/82.887 (89,7089%), +20 netas vs. CI #1591; quedan 242 líneas para el 90%.

Especificación y plan: [DOC-QA01-2026-045](../03_technical_specifications/qa01_vocal_autotune_modal_coverage_45.md) y [PLAN-GLOBAL-QA01-VOCAL-AUTOTUNE-2026-045](plan_qa01_vocal_autotune_modal_coverage_45.md).

### Paso 46: Selector de archivos y opciones PDF del importador
- [x] Baseline LCOV posmerge #1594: `score_import_file_picker.dart` 0/6; `pdf_import_options_panel.dart` 26/58; cobertura global 74.357/82.887 (89,7089%), 242 líneas pendientes. Ambos módulos conservaron el baseline del PR #1056.
- [x] Leer las plantillas canónicas y escribir especificación/plan antes de añadir pruebas.
- [x] Cubrir selección/cancelación/bytes ausentes/error y logger del selector; cubrir campos de páginas, política, perfil OMR, toggles, slider y diagnóstico opcional del panel.
- [x] Suite focal 5/5; selector 6/6 y panel 58/58 en LCOV local; analyzer sin issues, formato y diff limpios. Dos archivos de prueba suman 210 LOC.
- [x] CI #1595 y secret scan #620 pasaron; LCOV oficial PR #1057: 74.394/82.887 (89,7535%), +37 netas y ambas fuentes en 100%. Integrada por squash en `qa` como `1c7a45f3916dfdea8db45966d25c97f5d0a1cd2a`.
- [x] CI posmerge #1596 y secret scan #621 pasaron. LCOV oficial: 74.401/82.887 (89,7620%), +44 líneas vs. #1594; quedan 198 pendientes. El selector y panel PDF permanecen en 6/6 y 58/58.

Especificación y plan: [DOC-QA01-2026-046](../03_technical_specifications/qa01_importer_file_picker_pdf_options_46.md) y [PLAN-GLOBAL-QA01-IMPORTER-PDF-2026-046](plan_qa01_importer_file_picker_pdf_options_46.md).

### Paso 47: Pasadas de práctica lenta
- [x] Baseline LCOV posmerge #1596: `slow_practice_session_controller.dart` 0/23; global 74.401/82.887 (89,7620%), 198 líneas pendientes.
- [x] Leer plantillas y redactar especificación y plan antes de añadir pruebas.
- [x] Cubrir ausencia de progresión, reporte nulo, pasada inválida, puntaje bajo, racha y avance al completar tres pasadas limpias; suite focal 2/2, módulo 23/23, analyzer limpio y archivo bajo 700 LOC.
- [ ] Revisar CI y LCOV oficial del PR #1058 y posmerge; mantener la meta QA-01 abierta hasta 90%.

Especificación y plan: [DOC-QA01-2026-047](../03_technical_specifications/qa01_slow_practice_session_controller_coverage_47.md) y [PLAN-GLOBAL-QA01-SLOW-PRACTICE-2026-047](plan_qa01_slow_practice_session_controller_coverage_47.md).
