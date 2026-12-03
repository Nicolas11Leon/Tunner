# Implementation Plan: A2-US-7.5 TD-PSOLA No Subharmonics

## Metadatos del Plan
- **ID del Plan:** `PLAN-FASE2-DSP-2026-372`
- **Título de la Implementación:** Eliminación de Subarmónicos en TD-PSOLA mediante Marcas Fraccionales y Supresión de Dry Mix
- **Fase del Proyecto:** Fase 2 (Vocal AutoTune)
- **Estado:** `Completado`
- **ADR Relacionado:** `docs/04_adrs/0263_fractional_td_psola_no_subharmonics.md`
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_A2_US_7_5_td_psola_no_subharmonics.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Resolver el defecto DSP-25 asegurando que el reanálisis MPM de tomas desplazadas $\pm 1\text{--}3\text{ semitonos}$ a $220\text{ Hz}$ y $440\text{ Hz}$ se mantenga dentro de $\pm 10\text{ cents}$ del objetivo sin picos subarmónicos en $87\text{--}117\text{ Hz}$.

### 1.2 Límites del Alcance
- **Incluido:** `TdPsolaPitchShifter`, test unitario dedicado, documentación canónica (Casos de uso, Especificación Técnica, ADR, Plan de Implementación).
- **Excluido:** Cambios en la interfaz gráfica de usuario o en pasarelas de archivos.

---

## 2. Análisis de Dependencias y Tecnologías
- Dart SDK `^3.11.x`, Flutter SDK estable.
- Cero dependencias nativas externas adicionales (Pure Dart).

---

## 3. Plan Paso a Paso de Ejecución

- [x] Paso 1: Refactorización de `TdPsolaPitchShifter` con marcas fraccionales y sub-sample linear interpolation.
- [x] Paso 2: Eliminación de la mezcla dry cuando el shift es activo.
- [x] Paso 3: Escritura del test de regresión y subarmónicos `test/features/vocal_autotune/a2_us_7_5_td_psola_no_subharmonics_test.dart`.
- [x] Paso 4: Redacción de documentación técnica canónica en `docs/`.
- [x] Paso 5: Verificación con `dart format`, `flutter analyze` y pruebas unitarias (100% pasando).

---

## 4. Estrategia de Rollback
- Reversión mediante Git commit histórico en caso de regresión inprevista.

---

## 5. Criterios de Aceptación (Definition of Done)
- [x] Código adherido estrictamente a `AGENTS.md`.
- [x] Cero bucles de espera activa (`busy-waiting`).
- [x] Pruebas unitarias pasando al 100%.
- [x] Documentación y ADR redactados.
