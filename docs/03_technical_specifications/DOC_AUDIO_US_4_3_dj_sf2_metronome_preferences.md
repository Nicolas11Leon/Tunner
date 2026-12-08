# Especificación Técnica: AUDIO-US-4.3 - Persistencia de Preferencias Avanzadas de DJ Console, SoundFont y Metrónomo

- **ID del Documento:** `DOC-AUDIO-2026-4-3`
- **Título Oficial:** Persistencia y Restauración de Configuración Avanzada de DJ, SoundFont y Metrónomo
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-08
- **Última Modificación:** 2026-12-08
- **Fase Asociada:** Fase 4 (Audio Avanzado y DJ Suite)
- **Autor / Revisor Principal:** Equipo de Ingeniería Tunner / Audio Core

---

## 1. Resumen Ejecutivo (Executive Summary)

La presente especificación detalla la incorporación de 7 parámetros avanzados de configuración orientados al rendimiento en vivo de DJ, la síntesis de audio SoundFont (.sf2) y el metrónomo de práctica en la entidad global de persistencia de usuario `AppUserSettingsEntity`. Esto garantiza que las preferencias del usuario (como la curva del crossfader, el rango de pitch, key lock, sensibilidad del jog wheel, ruta activa de SoundFont, timbre y volumen del metrónomo) se conserven entre sesiones de forma determinista y offline-first.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Anteriormente, las preferencias operativas específicas del mezclador DJ (curva del crossfader, pitch range, key lock, jog sensitivity), el banco SoundFont activo y las propiedades del metrónomo se mantenían únicamente en estado efímero en memoria durante la ejecución de la aplicación, perdiéndose al cerrar la app o reiniciar el dispositivo.

### 2.2 Requerimientos Técnicos
- **CROSS-01:** Persistencia de `crossfaderCurve` (`equalPower`, `linear`, `fastCut`).
- **PITCH-01:** Persistencia de `pitchRangePercent` (rango flotante entre 1.0% y 100.0%, por defecto 8.0%).
- **LOCK-01:** Persistencia de `defaultKeyLock` (booleano, por defecto `true`).
- **JOG-01:** Persistencia de `jogSensitivity` (rango flotante entre 0.1 y 10.0, por defecto 1.0).
- **SF2-01:** Persistencia de `activeSoundFontPath` (`String?` opcional para bancos `.sf2` personalizados).
- **METR-01:** Persistencia de `metronomeTimbre` (String, por defecto `'woodblock'`).
- **METR-02:** Persistencia de `metronomeVolume` (rango flotante entre 0.0 y 2.0, por defecto 1.0).

---

## 3. Diseño Técnico y Arquitectura de la Solución

### 3.1 Capa de Dominio (`lib/features/persistence/domain/app_user_settings_entity.dart`)
Se extienden los campos inmutables de `AppUserSettingsEntity`:
- `final CrossfaderCurve crossfaderCurve;`
- `final double pitchRangePercent;`
- `final bool defaultKeyLock;`
- `final double jogSensitivity;`
- `final String? activeSoundFontPath;`
- `final String metronomeTimbre;`
- `final double metronomeVolume;`

### 3.2 Serialización y Resiliencia (`toMap` / `fromMap`)
Cada campo se serializa a tipos primitivos seguros de JSON (String, double, bool) y se deserializa validando rangos permitidos con recuperación automática ante corrupción de datos.

---

## 4. Plan de Pruebas y Validación (QA)

- [x] Pruebas unitarias de roundtrip JSON en `test/features/persistence/user_settings_resilience_test.dart`.
- [x] Verificación de análisis estático con `flutter analyze --no-pub`.
- [x] Ejecución de suite de pruebas de audio y consola DJ.
