# UC-259: Eliminación de Service Locator, Singletons Ocultos y Fallbacks Concretos en Presentación

- **ID:** `UC-259`
- **Historia Relacionada:** `#375` (`A2-US-8.2`)
- **Actores:** `StudioCompositionRoot` (Composición GUI), `HeadlessCompositionRoot` (Composición MCP/CLI), `MainAppShell`, `ModularStudioRackView`, `DjConsoleModal`, Suite de Verificación Arquitectónica (`ARCH-03`, `ARCH-04`, `ARCH-05`, `ARCH-06`).
- **Estado:** `Aprobado`

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
  Root["StudioCompositionRoot / main.dart"] --> UC1["UC-259.1: Proveer puertos tipados y ViewModels vía Provider/constructor"]
  Shell["MainAppShell y Vistas de Presentación"] --> UC2["UC-259.2: Consumir únicamente puertos de dominio y ViewModels tipados"]
  Services["Servicios Core (Audio, Patchbay, FileSystem, ThemeCatalog)"] --> UC3["UC-259.3: Instanciación explícita sin singletons factory"]
  ArchGate["Suite Arquitectónica (ARCH-03..06)"] --> UC4["UC-259.4: Verificar 0 Service Locator, 0 imports presentation->infrastructure y 0 singletons"]
```

---

## 2. Diagrama de Secuencia

```mermaid
sequenceDiagram
  participant Main as main.dart
  participant Root as StudioCompositionRoot
  participant Tree as MultiProvider
  participant Shell as MainAppShell
  participant Rack as ModularStudioRackView
  participant Patchbay as IStudioPatchbayRoutingService

  Main->>Root: StudioCompositionRoot.create()
  Root->>Patchbay: StudioPatchbayRoutingService() (instancia aislada)
  Main->>Tree: Provee IStudioWorkspaceFileSystem, IPlatformFileGateway, IAudioTranscoderPort
  Main->>Tree: Provee IStudioAudioDeviceMatrixService, IStudioMasterClockService, IStudioPatchbayRoutingService, IStudioLogger
  Main->>Tree: Provee TunerViewModel, StudioThemeController, factories/puertos
  Tree->>Shell: Monta MainAppShell (inyecta puertos/VMs tipados)
  Shell->>Patchbay: Publica/observa rutas usando instancia inyectada
  Shell->>Rack: Pasa ModularRackViewModel (con patchbay/puertos inyectados)
```

---

## 3. Precondiciones y Postcondiciones

### Precondiciones
1. Existen puertos de dominio puros en `lib/core/` (`IStudioAudioDeviceMatrixService`, `IStudioMasterClockService`, `IStudioPatchbayRoutingService`, `IStudioWorkspaceFileSystem`, `IPlatformFileGateway`, `IAudioTranscoderPort`, `IStudioLogger`).
2. `StudioCompositionRoot` y `HeadlessCompositionRoot` centralizan la construcción del grafo de dependencias.

### Postcondiciones
1. Ningún archivo bajo `lib/features/` o widgets de presentación lee `Provider<StudioCompositionRoot>`, `context.read<StudioCompositionRoot>()` ni `context.watch<StudioCompositionRoot>()`.
2. Ningún archivo en capa `presentation/` importa directamente archivos de `infrastructure/` o `data/` (`ARCH-04` = `0` violaciones en `architecture_debt_allowlist.dart`).
3. `StudioWorkspaceFileSystemService`, `StudioPatchbayRoutingService`, `StudioAudioEngine` y `StudioThemeCatalogService` carecen de singletons `factory` ocultos (`_instance`).
4. `root.patchbayService` se inyecta de forma explícita al shell, bridge DJ y rack modular sin instancias huérfanas.

---

## 4. Flujo Principal

1. `main.dart` crea `StudioCompositionRoot.create()` y expone exclusivamente los puertos de dominio y ViewModels tipados en `MultiProvider`.
2. `MainAppShell`, `ModularStudioRackView` y `DjConsoleModal` resuelven sus dependencias por constructor o por `context.read<IPort>()` / `context.read<ViewModel>()`.
3. Los paneles y widgets de `core/audio/presentation/` reciben `IStudioAudioDeviceMatrixService`, `IStudioMasterClockService` e `IStudioLogger` en lugar de clases concretas de `infrastructure/`.
4. El gate arquitectónico (`a2_us_8_2_no_service_locator_or_fallbacks_test.dart` e `import_graph_architecture_test.dart`) valida invariantes de bordes y ausencia de singletons.

---

## 5. Flujos Alternativos y de Error

- **FA-01 (Entorno de pruebas widget aislado sin `MultiProvider` completo):** Si un widget opcionalmente admite puerto nulo en test unitario, utiliza una implementación `NoOp*` de dominio puro (p. ej. `NoOpStudioLogger`, `NoOpAudioTranscoderPort`, `NoOpStudioWorkspaceFileSystem`, `NoOpPlatformFileGateway`) o modo degradado sin instanciar servicios concretos de `infrastructure/`.
- **FE-01 (Regresión en análisis estático de grafo):** Si se introduce un import `presentation -> infrastructure` o una lectura de `StudioCompositionRoot` en `lib/features/`, la suite `test/core/architecture/` falla inmediatamente bloqueando la integración.
