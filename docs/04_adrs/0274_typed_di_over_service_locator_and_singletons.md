# ADR-0274: Inyección de Dependencias Tipada sobre Service Locator y Singletons Ocultos

- **Estado:** `Accepted`
- **Fecha:** `2026-12-03`
- **Historia:** `#375` (`A2-US-8.2`)
- **Reglas Asociadas:** `ARCH-03`, `ARCH-04`, `ARCH-05`, `ARCH-06`

---

## Contexto

El proyecto Tunner evolucionó combinando un `StudioCompositionRoot` centralizado con lecturas directas de `context.read<StudioCompositionRoot>()` desde widgets y vistas de presentación (`MainAppShell`, `ModularStudioRackView`, `DjConsoleModal`), además de cuatro servicios con singletons `factory` ocultos (`StudioWorkspaceFileSystemService`, `StudioPatchbayRoutingService`, `StudioAudioEngine`, `StudioThemeCatalogService`) y 23 aristas directas `presentation -> infrastructure` en la lista de deuda `ARCH-04`.

Este patrón generaba:
1. Acoplamiento de la capa de presentación al contenedor completo de infraestructura.
2. Instancias huérfanas de `StudioPatchbayRoutingService()` y motores de audio en fallbacks de presentación que divergían de `root.patchbayService`.
3. Estado global mutable entre pruebas automatizadas debido a `_instance` estáticos.

---

## Decisión

Se adopta **Inyección de Dependencias Explícita y Tipada por Puerto/ViewModel** como único mecanismo permitido hacia la capa de presentación:

1. **Prohibición de Service Locator en Presentación (`ARCH-03`):** `main.dart` es el único punto de entrada que instancia `StudioCompositionRoot` y provee en `MultiProvider` los contratos de dominio (`IStudioWorkspaceFileSystem`, `IPlatformFileGateway`, `IAudioTranscoderPort`, `IStudioAudioDeviceMatrixService`, `IStudioMasterClockService`, `IStudioPatchbayRoutingService`, `IStudioLogger`) y los ViewModels tipados. Ningún archivo bajo `lib/features/` o `lib/core/**/presentation/` puede leer `StudioCompositionRoot`.
2. **Frontera Estricta `presentation -> domain` (`ARCH-04`):** Todos los widgets, paneles y ViewModels importan exclusivamente interfaces de `domain/` y nunca clases concretas de `infrastructure/`.
3. **Cero Fallbacks Concretos en Presentación (`ARCH-05`):** Se eliminan todos los `?? ConcreteService()` en `MainAppShell` y widgets de presentación; cuando una prueba aislada omite un puerto opcional, se usa un contrato `NoOp*` puro de dominio o comportamiento nulo seguro.
4. **Cero Singletons `factory` Ocultos (`ARCH-06`):** Se eliminan `_instance` y `factory ... => _instance` en `StudioWorkspaceFileSystemService`, `StudioPatchbayRoutingService`, `StudioAudioEngine` y `StudioThemeCatalogService`, convirtiéndolos en clases instanciables explícitamente desde `StudioCompositionRoot` / `HeadlessCompositionRoot`.

---

## Consecuencias

### Positivas
- Deuda `ARCH-04` reducida de `23` a `0` violaciones en `import_graph_architecture_test.dart`.
- Unificación real del bus de parcheo (`root.patchbayService`) entre `StudioCompositionRoot`, `MainAppShell`, `DjDeckPatchbayBridge`, `CompositionWorkspaceController` y `ModularRackViewModel`.
- Aislamiento completo entre pruebas unitarias y de widgets sin estado global compartido.

### Negativas / Trade-offs
- Los tests de widgets que antes dependían implícitamente del singleton `StudioPatchbayRoutingService()` deben inyectar o proveer explícitamente la instancia de `IStudioPatchbayRoutingService` bajo prueba.
- `main.dart` declara un mayor número de entradas explícitas en `MultiProvider`, haciendo visible todo el grafo de puertos consumidos por la UI.
