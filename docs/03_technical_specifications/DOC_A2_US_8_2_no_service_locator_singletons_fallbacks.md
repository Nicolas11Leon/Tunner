# Especificación Técnica: Eliminación de Service Locator, Singletons Ocultos y Fallbacks Concretos

## Metadatos del Documento

- **ID del Documento:** `DOC-ARCH-2026-82`
- **Título Oficial:** `Eliminación de Service Locator, Singletons Ocultos y Fallbacks Concretos en Presentación`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-03`
- **Última Modificación:** `2026-12-03`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Equipo de Arquitectura Tunner (#375)`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificación define la eliminación definitiva del antipatrón *Service Locator* (`context.read<StudioCompositionRoot>()`), los singletons ocultos mediante constructores `factory` con campo estático `_instance`, y las instanciaciones concretas de respaldo (`?? ConcreteService()`) en la capa de presentación de **Tunner**. Al reemplazar estas dependencias implícitas por inyección explícita de contratos de dominio (`I*Port` / `I*Service`) y ViewModels tipados desde `StudioCompositionRoot`, se reduce a cero la deuda arquitectónica `ARCH-04` (`presentation -> infrastructure`) y se garantiza aislamiento determinista en ejecución GUI y pruebas automatizadas.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Durante la Auditoría v2 se detectaron cuatro acoplamientos estructurales que degradan la testabilidad y violan las fronteras de Clean Architecture:
1. **Service Locator en UI (`ARCH-03`):** `MainAppShell`, `ModularStudioRackView` y `DjConsoleModal` leen `StudioCompositionRoot` directamente desde `BuildContext`, acoplando la capa de presentación al grafo completo de infraestructura.
2. **Violaciones de Frontera `presentation -> infrastructure` (`ARCH-04`):** 23 aristas registradas en `architecture_debt_allowlist.dart` donde widgets, paneles y ViewModels importan implementaciones concretas (`StudioAudioDeviceMatrixService`, `StudioMasterClockService`, `FfmpegAudioTranscoderService`, `StudioDebugLogger`, `StudioAudioEngine`, `StudioAudioInputEngine`, `StudioAudioHardwarePersistenceService`).
3. **Fallbacks Concretos en Presentación (`ARCH-05`):** Constructores y métodos en `MainAppShell`, `DjDeckPatchbayBridge`, `CompositionWorkspaceController` y `StudioThemeManagerModal` instancian servicios concretos cuando no reciben un parámetro opcional.
4. **Singletons `factory` Ocultos (`ARCH-06`):** `StudioWorkspaceFileSystemService`, `StudioPatchbayRoutingService`, `StudioAudioEngine` y `StudioThemeCatalogService` mantienen una instancia estática `_instance` retornada por su constructor por defecto, provocando contaminación de estado entre pruebas y divergencia respecto a `root.patchbayService`.

### 2.2 Fundamento Teórico / Físico / Musical
El procesamiento de audio en tiempo real (latencia objetivo $\le 10\text{ ms}$) y el enrutamiento de señales del Patchbay exigen determinismo en la propiedad (*ownership*) y ciclo de vida (`dispose()`) de motores PCM, relojes maestros y buses de canales. Un grafo acíclico con inyección explícita garantiza que una única instancia controlada por `StudioCompositionRoot` gobierne el bus de audio y transporte sin fugas ni colisiones de estado compartido.

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01 (`ARCH-03`):** Cero lecturas de `StudioCompositionRoot` (`Provider<StudioCompositionRoot>`, `context.read<StudioCompositionRoot>()`, `context.watch<StudioCompositionRoot>()`) dentro de `lib/features/` o widgets de presentación. `main.dart` provee exclusivamente puertos tipados y ViewModels.
- **REQ-02 (`ARCH-04`):** Reducción a `0` de las 23 aristas `presentation -> infrastructure` en `kAllowlistedBoundaryViolations` de `test/core/architecture/import_graph/architecture_debt_allowlist.dart`.
- **REQ-03 (`ARCH-05`):** Eliminación de fallbacks concretos en `MainAppShell` y widgets de presentación. Inyección explícita de `root.patchbayService` (`IStudioPatchbayRoutingService`) hacia shell, `DjDeckPatchbayBridge`, `CompositionWorkspaceController` y `ModularRackViewModel`.
- **REQ-04 (`ARCH-06`):** Eliminación de `static final ... _instance` y `factory ... => _instance` en `StudioWorkspaceFileSystemService`, `StudioPatchbayRoutingService`, `StudioAudioEngine` y `StudioThemeCatalogService`.

### 3.2 Casos de Borde y Condiciones de Error
- **Widget tests aislados sin árbol `MultiProvider` completo:** Los widgets y ViewModels aceptan inyección por constructor o `Provider` opcional y, en ausencia de hardware/servicios reales en pruebas unitarias, operan con contratos `NoOp*` de dominio puro o estado degradado explícito sin instanciar clases de `infrastructure/`.
- **Ciclo de vida (`dispose`):** `MainAppShell` solo dispone los ViewModels que crea localmente si no fueron provistos externamente, y nunca dispone servicios compartidos pertenecientes a `StudioCompositionRoot`.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
- Uso exclusivo de contratos puros existentes: `IStudioAudioDeviceMatrixService`, `IStudioMasterClockService`, `IStudioPatchbayRoutingService`, `IStudioWorkspaceFileSystem`, `IPlatformFileGateway`, `IAudioTranscoderPort`, `IStudioLogger`.
- Conversión de `StudioPatchbayRoutingService` (ubicado en `core/channels/domain/`) a constructor generativo estándar sin estado estático global.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
- Conversión de `StudioAudioEngine`, `StudioWorkspaceFileSystemService` y `StudioThemeCatalogService` a constructores generativos estándar sin `_instance`.
- `StudioCompositionRoot` instancia y conserva la propiedad única de cada servicio, exponiendo getters y factorías de ViewModels con `patchbayService` y `logger` inyectados.

### 4.3 Capa de Presentación (Presentation Layer)
- `lib/main.dart` monta en `MultiProvider` los puertos tipados (`IStudioWorkspaceFileSystem`, `IPlatformFileGateway`, `IAudioTranscoderPort`, `IStudioAudioDeviceMatrixService`, `IStudioMasterClockService`, `IStudioPatchbayRoutingService`, `IStudioLogger`) y ViewModels (`TunerViewModel`, `StudioThemeController`, etc.).
- `lib/core/audio/presentation/` (`studio_master_hardware_console_widget.dart`, `studio_master_meter_mini_pill_widget.dart` y `panels/*.dart`) tipados contra `IStudioAudioDeviceMatrixService`, `IStudioMasterClockService` e `IStudioLogger`.
- `lib/features/` (`main_app_shell.dart`, `modular_studio_rack_view.dart`, `dj_console_modal.dart`, `dj_console_view_model.dart`, `dj_track_loader_modal.dart`, `media_vault_viewmodel.dart`, `multitask_master_console_widget.dart`, `rack_unit_card.dart`, `score_import_tab_view.dart`) libres de imports a `infrastructure/` y de `StudioCompositionRoot`.

---

## 5. Criterios de Rendimiento y Benchmarking

- **Latencia Objetivo:** $\le 10\text{ ms}$ preservada; la inyección por constructor/interfaz no agrega asignaciones en hot paths de audio ni bucles de renderizado.
- **Consumo de CPU:** Cero overhead adicional en el hilo principal de Flutter.
- **Consumo de Memoria:** Eliminación de instancias duplicadas/huérfanas de motores de audio y patchbay en memoria.

---

## 6. Plan de Pruebas y Validación (QA)

- [x] Gate TDD `test/core/architecture/a2_us_8_2_no_service_locator_or_fallbacks_test.dart` validando `ARCH-03`, `ARCH-04`, `ARCH-05` y `ARCH-06`.
- [x] `test/core/architecture/import_graph/import_graph_architecture_test.dart` con `0` violaciones `ARCH-04`.
- [x] `flutter analyze --no-pub` con `0` issues.
- [x] Suites `test/core/architecture/`, `test/features/navigation/`, `test/features/modular_rack/`, `test/features/tuner/` y `test/mcp/` pasando al 100%.

---

## 7. Referencias Técnicas y Bibliografía

1. *Clean Architecture: A Craftsman's Guide to Software Structure and Design* — Robert C. Martin.
2. *Documentación Canónica del Proyecto Tunner (`AGENTS.md`, `DOC-AUDIT-2026-002`)*.
3. *Especificación oficial de Dart & Provider (`package:provider`)*.
