# ADR-0283: Presupuestos de Rendimiento, Hidratación Perezosa y Pipeline Zero-Jank

- **Estado:** Aceptado
- **Fecha:** 2026-12-07
- **Contexto:** `PLAN-PERF-OPT-2026-001` (`DOC-PERF-2026-001`)

## Contexto
Tunner integra múltiples módulos de audio en tiempo real (Afinador, Consola DJ, Rack Modular, Bóveda de Medios, Editor de Partituras SMuFL). El crecimiento funcional generó instanciación temprana de ViewModels y motores FFI duplicados en el arranque, rebuilds de pantalla completa a 30 Hz, decodificación/parseo síncrono en el hilo UI y retención duplicada de buffers PCM (`Float64List` + `Uint8List`).

## Decisión
1. **Hidratación Perezosa:** `MainAppShell` y `LazyIndexedStack` solo instancian e hidratan ViewModels y árboles de pestañas bajo demanda.
2. **Instancia Única FFI:** `StudioCompositionRoot` inyecta las instancias compartidas de `NativeAudioEngineFfi` y `NativeDspFfiBridge` hacia `DjDeckAudioService` y `TunnerOsKernel`.
3. **Telemetría Desacoplada:** Las actualizaciones a 30 Hz usan `ValueNotifier` granulares sin llamar `notifyListeners()` sobre el `ChangeNotifier` raíz.
4. **Off-Main-Thread Inyectable:** La decodificación WAV, parseo de `bravura_metadata.json` y exportación/persistencia pesada corren en `Isolate.run`, exponiendo banderas `runInIsolate` para pruebas `FakeAsync` sin usar `FLUTTER_TEST` en `lib/`.
5. **Memoria Determinista:** Los buffers PCM en `MediaVault` usan `Float32List`, `DjLiveMixRecorderEntity.appendChunk()` opera en $O(1)$ amortizado y todos los historiales/cachés tienen cotas superiores.

## Consecuencias
- **Positivas:** Arranque en frío más rápido, menor huella de RAM y CPU en reposo, y eliminación de frame drops durante reproducción y carga de activos sin eliminar ninguna funcionalidad.
- **Negativas / Trade-offs:** Mayor disciplina en pruebas unitarias/widget (requieren configurar `runInIsolate = false` cuando corren bajo `FakeAsync`).
