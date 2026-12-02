# Plan de Implementacion - B4: Conexion a Produccion del Offload a Isolates (SF2, .tunner, MCP, Mixdown, PDF)

## Metadatos del Plan

- **ID del Plan:** `PLAN-P1-PERF-2026-108`
- **Titulo de la Implementacion:** `Conexion de loadSoundFontFromBytesAsync, decodePackageAsync e importProjectFromTunnerBytesAsync a la UI y MCP; puerto IHeavyComputeRunner; fallback web; metrica de vitalidad del event loop`
- **Fase del Proyecto:** `Fase P1 (Estabilidad y Rendimiento - Auditoria v2, hallazgo B4 del PR #400)`
- **Estado:** `Completado`
- **ADR Relacionado:** [ADR-0216](../04_adrs/0216_heavy_compute_runner_port_and_async_wiring.md)
- **Documento Funcional Base:** [Especificacion de Offload a Isolates y Cache de Renderizado](../03_technical_specifications/heavy_compute_isolate_offload_specification.md) (`DOC-PERF-2026-107`, secciones 4.4 a 4.7 y 5.2)

---

## 1. Alcance y Objetivos de la Implementacion

### 1.1 Objetivo Primario
La auditoria del PR #400 detecto que las variantes `Async` entregadas en A2-US-1.7 no tenian llamadores en `lib/`: la UI y el servidor MCP seguian usando las versiones sincronas que bloquean el hilo principal. Este plan conecta esas rutas a produccion, con indicador de progreso y manejo de errores, y corrige las deudas colaterales (copias de entrada, fallback web, infraestructura en presentacion, constantes sin documentar y prueba flaky SEC-06).

### 1.2 Limites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - `InstrumentSoundFontSelectorModal`, `MainAppShell` (importacion `.tunner`) y `SynthDroneMcpModule` (`tunner_sf2_load_bank`) usan las rutas `Async`.
  - Puerto de dominio `IHeavyComputeRunner` (`lib/core/concurrency/`) con implementacion `IsolateHeavyComputeRunner` (Isolate.run con degradacion en web por importacion condicional) e inyeccion desde las raices de composicion.
  - `ITunnerPackageCodec.decodePackageAsync` y `ISoundFontSynthesizerService.loadSoundFontFromBytesAsync` en los contratos de dominio; APIs sincronas marcadas `@Deprecated`.
  - Retiro de `PedagogicalReportPdfIsolateHelper` de `presentation/`; `ScoreEditorController` y `SpectralComparatorModal` dejan de importar `dart:isolate`.
  - Mixdown: se envia al Isolate solo el PCM de activos referenciados por pistas audibles; constantes con nombre y derivacion documentada.
  - Reemplazo de la metrica de la prueba SEC-06 (y de SYN-36) por la razon de vitalidad `L`.
  - Pruebas que demuestran que modal, shell y modulo MCP usan la ruta asincrona.
- **Excluido (Out-of-Scope) y deuda registrada:**
  - **D-1:** `MediaVaultViewModel` (presentacion) conserva `dart:isolate` en `_decodeAndSliceWavInIsolate` y `_sliceWavInIsolate`. Migrarlo exige inyectar el puerto en `MediaVaultViewModel` y reutilizar `TimelineMixdownIsolateHelper.sliceWavFromMsAsync`; se pospone para no ampliar el alcance de este PR.
  - **D-2:** Llamadas `Isolate.run` directas en `lib/mcp/modules/*`, `local_project_storage_repository.dart` y los motores de dominio ya listados en `architecture_debt_allowlist.dart` (`ARCH-09`). El servidor MCP es un binario AOT de escritorio, sin objetivo web.
  - **D-3:** Pasar la ruta del archivo al Isolate (lectura dentro del Isolate) para eliminar la copia de entrada de `.tunner`/`.sf2` en el hilo principal (ver `DOC-PERF-2026-107`, seccion 4.4).
  - **D-4:** El offload del parseo SF2 no reduce el tiempo de hilo principal con el parser actual (vistas `Int16List`, ver seccion 4.4 de la especificacion); se mantiene por consistencia con la auditoria y por bancos con miles de zonas.

---

## 2. Analisis de Dependencias y Tecnologias

- **Dart SDK / Flutter SDK:** el SDK fijado en CI (Flutter 3.41.9, canal estable). Sin dependencias nuevas.
- **Importacion condicional (`dart.library.js_interop`):** `runInBackground` usa `Isolate.run` en nativo y ejecucion en el mismo hilo en web. Es Dart puro (sin `package:flutter`) porque el servidor MCP AOT (`dart build cli`) compila `SoundFontSynthesizerService` y `TunnerPackageCodecService`; el `compute` de Flutter arrastraria `dart:ui` y romperia ese binario. Vive solo en `core/concurrency/infrastructure/`; `domain/` permanece sin `dart:isolate` ni Flutter.
- **Riesgo Tecnologico:** sin FFI. Afecta el bucle principal de forma positiva (menos bloqueo). Riesgo residual: copia de entrada al Isolate (pico 2x), documentado.

---

## 3. Plan Paso a Paso de Ejecucion

### Paso 1: Capa de Dominio
- [x] `IHeavyComputeRunner` y `InlineHeavyComputeRunner` (`lib/core/concurrency/domain/`).
- [x] `ITunnerPackageCodec.decodePackageAsync`; `ISoundFontSynthesizerService.loadSoundFontFromBytesAsync`; variantes sincronas `@Deprecated`.

### Paso 2: Capa de Infraestructura / Datos
- [x] `IsolateHeavyComputeRunner` y `runInBackground` (`compute`).
- [x] `SoundFontSynthesizerService`, `TunnerPackageCodecService` y `TimelineMixdownIsolateHelper` usan `runInBackground`.
- [x] Mixdown: `collectReferencedPcm` y `renderWavMixdownFromPcm`; constantes `minMixdownDurationMs`, `placeholderClick*`, `maxClipGain`, `hardClipLimit`.

### Paso 3: Capa de Presentacion
- [x] Modal SF2: `LinearProgressIndicator`, botones deshabilitados durante la carga, `finally` con `mounted`.
- [x] Shell: `SnackBar` de progreso, `try/catch` con mensaje de error, comprobaciones `mounted` tras cada `await`.
- [x] MCP: `await loadSoundFontFromBytesAsync`.
- [x] `TunerViewModel.heavyComputeRunner`, `ScoreEditorController` y `SpectralComparatorModal` usan el puerto; `StudioCompositionRoot` y `HeadlessCompositionRoot` inyectan `IsolateHeavyComputeRunner`.

### Paso 4: Pruebas, Verificacion y Limpieza
- [x] `flutter analyze --no-fatal-infos` sin hallazgos.
- [x] Pruebas `b4_*` (modal, shell, MCP, runner, mixdown, comparador) y `a2_us_1_7_*` reescrita con la metrica `L`.
- [x] Suites `audio_synthesizer`, `navigation`, `mcp`, `core/performance` y arquitectura en verde.

---

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauracion Git:** `origin/qa` previo a la rama `fix/b4-wire-isolate-offload`.
- **Mitigacion Inmediata:** cada llamador conserva su variante sincrona (`@Deprecated`); revertir un commit individual restituye la ruta bloqueante de ese componente sin afectar al resto. Inyectar `InlineHeavyComputeRunner` en la raiz de composicion desactiva el offload de PDF y comparador sin tocar codigo.

---

## 5. Criterios de Aceptacion (Definition of Done)

- [x] Codigo adherido a [AGENTS.md](../../AGENTS.md).
- [x] Cero busy-waiting en Isolates y subprocesos.
- [x] Pruebas unitarias y de widget pasando al 100% en las suites afectadas.
- [x] Especificacion `DOC-PERF-2026-107` actualizada y ADR-0216 redactado.
- [ ] Aprobacion explicita del creador/mantenedor principal.
