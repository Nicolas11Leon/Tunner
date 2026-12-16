# Plan QA-01 #32: casos límite de lowering MusicXML

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-QA01-MUSICXML-LOWERING-2026-32`
- **Título de la Implementación:** Pruebas para fallback y transformaciones de `MusicXmlLowerer`
- **Fase del Proyecto:** `Global`
- **Estado:** `En Progreso`
- **ADR Relacionado:** N/A; se verifica el contrato existente.
- **Documento Funcional Base:** [Especificación de lowering MusicXML](../03_technical_specifications/qa01_musicxml_lowering_coverage_32.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Mejorar cobertura de los 70 renglones no cubiertos identificados en `musicxml_score_lowering.dart` (217/287, 75,6%) con fixtures pequeños que validen salidas musicales correctas.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Tests de exportación jerárquica y FullSongScore con fallbacks, overrides por parte, tempo, tuplets y partición de compases.
- **Excluido (Out-of-Scope):** Cambios al lowerer, serializer, esquemas XML, modelos de teoría y dependencias.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** SDK Dart/Flutter fijados por el repositorio; `xml` y `flutter_test` existentes.
- **Riesgo Tecnológico:** No introduce dependencias nativas/FFI ni cambia el rendimiento de producción.

## 3. Plan Paso a Paso de Ejecución

1. Crear casos a través de las APIs públicas `exportScore` y `exportFullSongScore`.
2. Verificar estructura XML y contenido musical de las rutas objetivo, incluyendo los límites de compás.
3. Ejecutar suites MusicXML relacionadas y revisar línea por línea el delta LCOV.
4. Ejecutar análisis, formato, límite LOC y `git diff --check`; registrar los resultados en CI del PR.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `bae1f3364772a708ed1d6051ada9e5e1fa33142c`.
- **Mitigación Inmediata:** Revertir únicamente el commit de pruebas/documentación si alguna aserción contradice el contrato XSD o altera datos musicales.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Casos de fallback, mapas por parte, tempo y tuplets pasan con el serializador XSD existente (13/13).
- [ ] El código de producción permanece sin cambios salvo defecto reproducible documentado.
- [x] Suite de regresión combinada 20/20; analyzer y formato pasan; focal LCOV del lowerer sube de 217/287 a 285/287 (+68); `git diff --check` limpio.
- [x] CI PR #1545 y secret scan #569 pasaron; LCOV oficial reporta 285/287 en el lowerer y 73.808/82.886 combinado (+70 netas; restan 790 líneas).
- [ ] CI post-merge confirma LCOV combinado y #810 permanece abierta hasta 90%.
