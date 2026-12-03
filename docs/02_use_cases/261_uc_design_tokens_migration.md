# Caso de Uso 261: Migración de Tokens de Diseño e Iconografía Canónica (US-9)

## 1. Resumen y Objetivos
Migración completa de los usos dispersos de colores hardcodeados `Color(0xFF...)` e iconografía nativa de Material (`Icons.*`) fuera del módulo `lib/core/design_system/` hacia el sistema de diseño centralizado (`StudioThemeScope.tokensOf(context)` / `StudioDesignTokens`) y la iconografía canónica (`StudioIcon(StudioIconId.xxx, ...)`) para preservar la identidad visual y garantizar la accesibilidad y soporte de temas de estudio (OLED, Dark, Light).

## 2. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    UI[Widgets de UI Fuera de DesignSystem] -->|Consulta Tokens| ThemeScope[StudioThemeScope.tokensOf context]
    UI -->|Renderiza Iconos| StudioIcon[StudioIcon StudioIconId.xxx]
    ThemeScope --> Tokens[StudioDesignTokens / StudioSemanticColors]
    StudioIcon --> Catalog[StudioIconCatalog y Assets PNG/SVG]
```

## 3. Diagrama de Flujo / Secuencia

```mermaid
sequenceDiagram
    participant User as Usuario / Test
    participant Widget as Widget UI
    participant Scope as StudioThemeScope
    participant Icon as StudioIcon
    
    User->>Widget: Renderiza vista de estudio
    Widget->>Scope: tokensOf(context)
    Scope-->>Widget: StudioDesignTokens actuales
    Widget->>Icon: StudioIcon(StudioIconId.transportPlay, size: 24)
    Icon-->>User: Renderiza asset optimizado o fallback canónico
```

## 4. Precondiciones y Postcondiciones
- **Precondiciones:** Existencia de `StudioDesignTokens`, `StudioThemeScope` y `StudioIcon`.
- **Postcondiciones:** 0 usos residuales de `Icons.*` y colores `0xFF` no tokenizados fuera de `lib/core/design_system/` (excluyendo comentarios y literales de diseño core). Todos los tests de arquitectura, diseño y navegación pasando exitosamente.
