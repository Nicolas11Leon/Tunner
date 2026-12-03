# ADR 0276: Design Tokens and StudioIcon Migration (US-9)

## Status
Accepted

## Context
Tunner Studio requires consistent visual typography, tokenized coloring across OLED/Dark/Light themes, and scalable vector/raster icons (`StudioIcon`) instead of hardcoded `Icons.*` and raw `Color(0xFF...)` values.

## Decision
1. Mandate migration of all feature and core presentation code (excluding `lib/core/design_system/` and `lib/features/tuner/presentation/tuner_viewmodel.dart`) to use `StudioThemeScope.tokensOf(context)` and `StudioIcon(StudioIconId.xxx)`.
2. Enforce strict checks via automated tests (`test/core/design_system/us_9_tokens_migration_test.dart`) ensuring zero prohibited residual usages.

## Consequences
- High visual consistency and maintainability across all studio modules.
- Complete support for multi-skin theme switching and vector asset scaling.
