# ADR 0216: Puerto IHeavyComputeRunner y Conexion de las Rutas Asincronas a Produccion (Auditoria v2 - B4)

- **Estado:** Aprobado
- **Fecha:** 2026-11-30
- **Autor:** Equipo Tunner
- **Documento Base:** [DOC-PERF-2026-107](../03_technical_specifications/heavy_compute_isolate_offload_specification.md) y [ADR-0215](0215_heavy_compute_isolate_offload_and_render_caching.md)

---

## 1. Contexto

ADR-0215 introdujo `loadSoundFontFromBytesAsync`, `decodePackageAsync` e `importProjectFromTunnerBytesAsync`, pero la auditoria del PR #400 verifico que ningun llamador en `lib/` las usaba: el modal de SoundFont, el shell de navegacion y el modulo MCP `tunner_sf2_load_bank` seguian invocando las versiones sincronas. Ademas, `PedagogicalReportPdfIsolateHelper`, `ScoreEditorController` y `SpectralComparatorModal` importaban `dart:isolate` desde `presentation/`, y `Isolate.run` no funciona en Flutter web.

## 2. Decision

1. **Puerto de dominio `IHeavyComputeRunner`** (`lib/core/concurrency/domain/`): `Future<R> run<R>(FutureOr<R> Function() job)`. La presentacion depende solo de este contrato. `InlineHeavyComputeRunner` (dominio, mismo hilo) es el valor por defecto en pruebas; `IsolateHeavyComputeRunner` (infraestructura) se inyecta desde `StudioCompositionRoot` y `HeadlessCompositionRoot`.
2. **Un unico punto de despacho `runInBackground`** (`core/concurrency/infrastructure/`) en Dart puro con importacion condicional: `Isolate.run` en nativo y ejecucion en el mismo hilo en web (no se usa `compute` porque `package:flutter` no compila en el binario MCP AOT). Las capas `data/` e `infrastructure/` lo usan directamente; no se admite `Isolate.run` nuevo fuera de este punto.
3. **Contratos de dominio con variante asincrona:** `ITunnerPackageCodec.decodePackageAsync` e `ISoundFontSynthesizerService.loadSoundFontFromBytesAsync`. Las variantes sincronas se conservan `@Deprecated` (sin llamadores en `lib/`) para pruebas deterministas.
4. **UI con retroalimentacion:** el modal SF2 muestra `LinearProgressIndicator`; el shell muestra un `SnackBar` de progreso; ambos manejan errores y comprueban `mounted` tras cada `await`.
5. **Mixdown:** el Isolate recibe solo `Map<String, Float64List>` de los activos referenciados por pistas audibles, no `assetsById` completo.
6. **Prueba de vitalidad:** la metrica `L = N_obs / N_esp` (heartbeat de 5 ms) sustituye al hueco maximo entre ticks.
7. **`TransferableTypedData` descartado en la frontera:** `fromList` copia los bytes, por lo que el pico 2x no cambia; se documenta y se registra como deuda la lectura por ruta dentro del Isolate.

## 3. Consecuencias

### 3.1 Positivas
- El hilo de UI deja de bloquearse al importar `.tunner` y el servidor MCP y la UI usan la ruta asincrona para `.sf2` (el beneficio medido es para `.tunner`; el parseo SF2 es casi O(1), ver seccion 4.4 de la especificacion) (medido: `.tunner` de 27 MB, decode sincrono 416 ms, `L = 0.98` asincrono).
- Presentacion libre de `dart:isolate` en `ScoreEditorController` y `SpectralComparatorModal`; la infraestructura PDF sale de `presentation/`.
- Un solo lugar concentra el fallback web.

### 3.2 Compromisos y Mitigaciones
- En web el trabajo pesado vuelve al hilo principal (sin offload). Es una degradacion funcional explicita, no un fallo.
- La copia de entrada al Isolate mantiene un pico de memoria 2x sobre los bytes de entrada (2 x el tamano del archivo importado); deuda D-3 en el plan.
- `MediaVaultViewModel` conserva `dart:isolate` en presentacion (deuda D-1).
