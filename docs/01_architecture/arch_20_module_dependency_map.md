# Mapa de dependencias de módulos

## Metadatos del Documento

- **ID del Documento:** `DOC-ARCH-2026-ARCH20`
- **Título Oficial:** Mapa de dependencias de módulos de Tunner
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-11`
- **Última Modificación:** `2026-12-11`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Mantenedor del proyecto`

## 1. Resumen Ejecutivo

Este documento describe el mapa estático de módulos observado en el repositorio Tunner. Registra dependencias entre el paquete Flutter raíz, los paquetes Dart `tunner_core` y `tunner_mcp`, y los grupos `app/`, `core/`, `features/` y `mcp/`. Sirve como referencia para revisar cambios de arquitectura y detectar acoplamientos nuevos.

El mapa refleja imports y manifiestos existentes al redactarse. No afirma que cada módulo satisfaga todas las reglas de Clean Architecture ni reemplaza un análisis automatizado de ciclos. El diagrama de alto nivel se acompaña de límites y observaciones comprobables.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El repositorio contiene la aplicación Flutter, 32 módulos bajo `lib/features/`, capacidades compartidas en `lib/core/`, el composition root en `lib/app/` y la integración MCP de la aplicación en `lib/mcp/`. Además, hay dos paquetes Dart independientes en `packages/`. Sin una vista común, es fácil confundir paquetes independientes con directorios del paquete raíz.

### 2.2 Fundamento

Este es un inventario estructural derivado del código, no una especificación acústica. A → B indica que A importa, exporta o declara dependencia de B; no implica por sí solo una llamada en tiempo de ejecución.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento y Requerimientos

- **REQ-01:** Identificar la raíz Flutter, los paquetes locales y los grupos `app/`, `core/`, `features/` y `mcp/`.
- **REQ-02:** Mostrar dependencias observadas, sin inferirlas solamente por nombres de directorios.
- **REQ-03:** Contrastar cada actualización con manifiestos e imports relevantes.

### 3.2 Casos de Borde y Condiciones

- Imports relativos pueden atravesar directorios y no aparecen en consultas basadas solo en imports `package:`; una consulta parcial no prueba ausencia de dependencias.
- `lib/mcp/` pertenece al paquete raíz; `packages/tunner_mcp/` es un paquete Dart aparte. El primero tiene adaptadores y reexports del segundo.
- El diagrama agrupa features; no afirma ausencia de ciclos a nivel de archivos.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Módulos observados

- **Paquete raíz `tunner` (Flutter):** `pubspec.yaml` declara Flutter, plugins y librerías de la app, más dependencias path a `tunner_core` y `tunner_mcp`. Incluye `lib/main.dart`, `lib/app/`, `lib/core/`, `lib/features/` y `lib/mcp/`.
- **`lib/app/`:** contiene `StudioCompositionRoot` e integración IPC GUI. El composition root importa implementaciones y contratos de `core/`, servicios/repositorios de features y `package:tunner_mcp`; es el punto de ensamblado observado.
- **`lib/core/`:** capacidades compartidas organizadas, entre otras, en audio, channels, concurrency, design_system, docking, domain, drag_drop, dsl, file_system, logging, music_domain, notation, packaging, terminal y theme. Sus subdirectorios usan `domain`, `data`, `infrastructure`, `application` o `presentation` según el módulo; la estructura no es uniforme.
- **`lib/features/`:** 32 directorios de producto. Varios poseen subcapas domain/data/presentation; otros son parciales.
- **`lib/mcp/`:** integración MCP de la aplicación: facade, IPC, módulos, protocolo y seguridad; tiene reexports/adaptadores hacia `tunner_mcp`.
- **`tunner_core`:** paquete Dart puro en `packages/tunner_core`; declara `meta` como dependencia de ejecución. `tunner_mcp` depende de él.
- **`tunner_mcp`:** paquete Dart puro en `packages/tunner_mcp`; declara `tunner_core`, `args` y `meta`. Su API pública exporta el core y piezas MCP.

### 4.2 Diagrama de dependencias

```mermaid
flowchart LR
  subgraph Root[Paquete raíz: tunner Flutter]
    Main[lib/main.dart]
    App[lib/app: composición e integración]
    Core[lib/core: capacidades compartidas]
    Features[lib/features: 32 módulos]
    MCPApp[lib/mcp: integración MCP de la app]
    Main --> App
    Main --> Features
    App --> Core
    App --> Features
    App --> MCPApp
    Features --> Core
    MCPApp --> Core
    MCPApp --> MCPPkg
  end
  MCPPkg[packages/tunner_mcp]
  TunnerCore[packages/tunner_core]
  Root -. dependencia declarada .-> MCPPkg
  Root -. dependencia declarada .-> TunnerCore
  MCPPkg --> TunnerCore
  Features -. algunos imports observados .-> TunnerCore
  Flutter[Flutter SDK y plugins]
  Root -. dependencias declaradas .-> Flutter
```

**Lectura:** `App → Core/Features/MCPApp` se verifica en los imports de `studio_composition_root.dart`; `MCPApp → MCPPkg` aparece en reexports/imports de `lib/mcp/`; `MCPPkg → TunnerCore` está declarado en el manifiesto MCP. Las dependencias directas de la raíz con ambos paquetes están declaradas en `pubspec.yaml`. El dibujo agrupa módulos para legibilidad.

### 4.3 Límites para revisión

1. El dominio compartido debe evitar Flutter y plugins; comprobar imports al cambiar dominio.
2. Features pueden consumir capacidades compartidas de `core`; dependencias entre features deben quedar explícitas y justificadas. Se observó una importación de `features/dj_console/domain/dj_crossfader_entity.dart` desde `features/persistence/domain/app_user_settings_entity.dart`.
3. `app/` actúa como ensamblador observado; la existencia del composition root no prueba que todas las vistas usen contratos.
4. `tunner_core` permanece Dart puro según su manifiesto e imports revisados; no declara dependencia de MCP ni Flutter.
5. Mantener explícita la diferencia entre `lib/mcp/` y `packages/tunner_mcp/`.

## 5. Criterios de Rendimiento y Benchmarking

No aplica: este cambio documenta estructura y no altera código ejecutable ni rutas críticas.

## 6. Plan de Pruebas y Validación (QA)

- [x] Contrastar paquetes y dependencias con los tres manifiestos `pubspec.yaml`.
- [x] Contrastar composición con imports de `lib/app/studio_composition_root.dart`.
- [x] Contrastar integración MCP con imports/reexports de `lib/mcp/`.
- [ ] Validación automatizada Mermaid: no se encontró herramienta configurada para este propósito.
- [ ] Recalcular el mapa al cambiar límites de paquetes o dependencias entre grupos.

## 7. Referencias Técnicas y Bibliografía

1. [`pubspec.yaml`](../../pubspec.yaml)
2. [`packages/tunner_core/pubspec.yaml`](../../packages/tunner_core/pubspec.yaml)
3. [`packages/tunner_mcp/pubspec.yaml`](../../packages/tunner_mcp/pubspec.yaml)
4. [`StudioCompositionRoot`](../../lib/app/studio_composition_root.dart)
5. [Módulo MCP de la aplicación](../../lib/mcp/)
