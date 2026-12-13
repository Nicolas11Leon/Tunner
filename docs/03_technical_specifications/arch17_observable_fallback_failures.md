# DOC-ARCH-17: fallbacks observables en audio, persistencia e importación

- **Estado:** Draft
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 1
- **Autor / Revisor Principal:** Tunner maintainers

## 1. Resumen ejecutivo

Algunos servicios preservan disponibilidad al capturar errores y continuar con valores de respaldo. Cuando la captura omite el error original, una transcripción lenta, una ruta temporal inesperada o una pista sin audio pueden parecer una operación exitosa. Este documento clasifica las capturas del alcance y exige registrar los fallos de operación antes de conservar el fallback.

## 2. Contexto del problema y alcance

El cambio cubre el isolate de transcripción WAV de `UniversalScoreImporterService`, el proveedor de directorio de `JsonLocalPersistenceService` y la disponibilidad/carga del grafo en `DjDeckAudioService`. No introduce un tipo global de error ni cambia contratos públicos de importación, persistencia o reproducción.

## 3. Inventario y tratamiento

| Servicio y captura | Clasificación | Tratamiento |
|---|---|---|
| `UniversalScoreImporterService._transcribeAudioOffMainThread` | El isolate falla y se ejecuta la transcripción síncrona de respaldo. El fallback conserva el resultado, pero puede ocultar la causa y carga al llamador. | Registrar error y stack trace antes del fallback. |
| `JsonLocalPersistenceService._defaultDocumentsPath` | El plugin de directorio no está disponible y se usa `Directory.systemTemp`. | Registrar la excepción; conservar la ruta temporal existente. |
| `DjDeckAudioService._createSafeGraphEngine` | No se puede crear el grafo nativo y se usa el motor de canal. | Registrar error o indisponibilidad; mantener selección de motor existente. |
| `DjDeckAudioService._loadDeckTrackInternal` lectura de ruta | La ruta no puede leerse para el grafo nativo. | Registrar error; mantener el resultado de carga/fallback actual. |
| `DjDeckAudioService._loadDeckTrackInternal` carga del grafo | El buffer no se puede decodificar o enviar al grafo; el deck queda silenciado. | Registrar error con deck/ruta; conservar el estado de silencio para no emitir audio inválido. |
| `NativeAudioEngineFfi` inicialización y enumeración de dispositivos | Sonda de capacidad FFI; el estado queda expuesto por `isNativeAvailable` y la enumeración devuelve salidas predeterminadas. | Fallback de plataforma deliberado y observable mediante el contrato existente. |
| `NativeSequencerFfi` inicialización | Sonda de capacidad FFI; el estado queda expuesto por `isAvailable`. | Fallback de plataforma deliberado y observable mediante el contrato existente. |
| `PlatformFileGateway` directorio de estudio opcional | La carpeta depende de un plugin no disponible. | Omitir solo esa entrada; el resto de directorios sigue disponible. |
| `PracticeRecorderService` detección de `ServicesBinding` | Comprobación de presencia de binding en el runtime. | Retornar `false`; no representa una operación de usuario fallida. |
| `AtomicFileWriter` limpieza de temporal y fsync de directorio | Errores secundarios de limpieza o sincronización best-effort. | Mantener el error principal/rethrow; documentar la operación secundaria como best-effort. |
| `LocalProjectStorageRepository` restauración, limpieza y resolución de symlink | Mantener backup para recuperación manual o ruta léxica conservadora. | Mantener backup/ruta y propagar el error de operación principal. |

## 4. Diseño técnico y arquitectura

Se reutiliza el logger de dominio existente. Las rutas con fallback informan el error original junto a componente y operación; la UI y la serialización del resultado no cambian. La inferencia de extensión de audio queda en una función pura de datos para conservar el límite de tamaño del servicio DJ.

## 5. Rendimiento y seguridad

El registro ocurre solo en rutas de error y queda fuera del callback de audio. Se conserva el silencio del deck ante una fuente inválida. La ruta temporal sigue siendo local, y las rutas de proyecto mantienen su resolución segura.

## 6. Plan de pruebas y validación

- [x] Forzar ruta DJ ausente y fallo al cargar el grafo; comprobar registro, stack trace y silencio seguro del deck.
- [x] Forzar fallo del isolate y comprobar que registra el error y stack trace antes del fallback.
- [x] Forzar error del proveedor de directorio y comprobar logger, stack trace y ruta temporal.
- [x] Verificar la reproducción DJ con grafo ausente, lectura fallida y buffer inválido mediante los tests de regresión del servicio.
- [x] `flutter analyze --no-pub`, suites focalizadas, arquitectura/Tarjan y CI completo sobre el commit actualizado; Tunner CI #1112 y secret scan #129 pasaron.

## 7. Referencias

1. [ADR-0302](../04_adrs/0302_arch17_observable_fallback_failures.md)
2. [Plan ARCH-17](../01_implementation_plans/plan_arch17_observable_failures.md)
