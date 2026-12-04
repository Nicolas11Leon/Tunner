# ADR 0281: Expansión a 10 Estudios Simulables Clase GarageBand y EnsembleStudiosMcpModule

- **Estado:** Aceptado
- **Fecha:** 2026-12-03
- **Relacionado:** Issue `#491` (portado desde PR `#481` con `Co-authored-by: Mateo <mateo@tunner.local>`)

## Contexto
El PR `#481` de Mateo proponía expandir los 4 estudios base (`#485` / `PR #487`) a 10 estudios simulables (`EnsembleInstrumentStudioEngine`, `GarageBandMultiInstrumentHubWidget` y `EnsembleStudiosMcpModule`), pero estaba ramificado desde una base anterior a P8 / US-9 / US-10 y duplicaba los 59 archivos ya integrados en `#484`, `#485` y `#486`.

## Decisión
1. **Extracción limpia sobre `qa`:** Se cerró el PR `#481` y se portaron únicamente los 4 artefactos nuevos bajo el issue `#491` con co-autoría (`Co-authored-by: Mateo <mateo@tunner.local>`).
2. **Alineación con `qa` post-P8 y US-9:**
   - En `GarageBandMultiInstrumentHubWidget`, se actualizó el import de `score_tree.dart` a `package:tunner/core/music_domain/score_tree.dart` y se migraron los 4 colores y el ícono a `StudioThemeScope.tokensOf(context)` y `StudioIcon(StudioIconId.moduleScoreSheet)`.
   - En `TunnerMcpBootstrap`, se registró `EnsembleStudiosMcpModule(facade)` incrementando `expectedModuleCount` de `22` a `23`.
3. **Documentación sin colisiones:** Se asignaron `UC 266` y `ADR 0281` en reemplazo de `UC-112` / `ADR 0226` del fork original.

## Consecuencias
- **Positivas:** 10 estudios interactivos operativos offline, 23 módulos MCP verificados en E2E, 0 violaciones de tokens US-9 y grafo de imports acíclico (`ARCH-07`).
- **Negativas / Trade-offs:** Ninguno.
