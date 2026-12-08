# Plan de Implementación: AUDIO-US-4.3 - Persistencia de Preferencias Avanzadas de DJ Console, SoundFont y Metrónomo

- **ID del Plan:** `PLAN-AUDIO-US-4-3-2026-12`
- **Título de la Implementación:** Persistencia de Preferencias Avanzadas de DJ Console, SoundFont y Metrónomo en `AppUserSettingsEntity`
- **Fase del Proyecto:** Fase 4 (Audio Avanzado y DJ Suite)
- **Estado:** Aprobado
- **ADR Relacionado:** N/A (Extensión directa del modelo de persistencia de usuario)
- **Documento Funcional Base:** `docs/03_technical_specifications/DOC_AUDIO_US_4_3_dj_sf2_metronome_preferences.md`

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Persistir de forma robusta y segura las preferencias avanzadas de la consola DJ, síntesis SoundFont y metrónomo (`crossfaderCurve`, `pitchRangePercent`, `defaultKeyLock`, `jogSensitivity`, `activeSoundFontPath`, `metronomeTimbre`, `metronomeVolume`) dentro de `AppUserSettingsEntity`, asegurando serialización JSON completa y restauración limpia en el arranque (Offline-first / Local persistence).

### 1.2 Límites del Alcance (Scope Boundaries)
- **Incluido (In-Scope):**
  - Adición de los 7 campos en `AppUserSettingsEntity` con sus respectivos valores por defecto canónicos.
  - Actualización de `toMap()` y `fromMap()` con validación de rangos y tolerancia a corrupción.
  - Pruebas unitarias de roundtrip JSON para todas las nuevas preferencias.
  - Documentación técnica, plan de implementación y caso de uso formal con diagramas Mermaid.
- **Excluido (Out-of-Scope):**
  - Modificación de la interfaz gráfica de usuario de ajustes (fuera del alcance de esta tarea específica).

---

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:**
  - Dart SDK: `^3.11.x`
  - Flutter SDK: Versión estable del canal oficial.
- **Riesgo Tecnológico:**
  - Cero dependencias nativas o FFI adicionales; reutiliza la serialización JSON nativa de Dart y el almacenamiento local existente.

---

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio y Modelo de Persistencia
- [x] Actualizar `AppUserSettingsEntity` en `lib/features/persistence/domain/app_user_settings_entity.dart` para incluir los 7 parámetros de DJ, SoundFont y Metrónomo.
- [x] Implementar parsing seguro con límites y manejo de entradas corruptas en `fromMap()`.

### Paso 2: Pruebas Unitarias de Resiliencia y Roundtrip
- [x] Agregar pruebas exhaustivas en `test/features/persistence/user_settings_resilience_test.dart` verificando serialización y deserialización JSON roundtrip de todas las nuevas preferencias.

### Paso 3: Verificación y QA
- [x] Ejecutar `dart format`, `flutter analyze --no-pub`, y pruebas en `test/core/audio/` y `test/features/dj_console/`.

---

## 4. Estrategia de Rollback (Plan de Contingencia)
- **Punto de Restauración Git:** Rama `qa` previa a los cambios.
- **Mitigación Inmediata:** Reversión del commit en caso de fallo en análisis estático o pruebas.

---

## 5. Criterios de Aceptación (Definition of Done)
- [x] Código adherido estrictamente a las reglas de `AGENTS.md`.
- [x] Cero advertencias en `flutter analyze --no-pub`.
- [x] Pruebas unitarias de persistencia pasando al 100%.
- [x] Documentación técnica, plan e caso de uso redactados.
