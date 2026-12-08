# Documentación Técnica: AUDIO-US-4.2 Perfiles de Audio y Presets Profesionales

- **ID del Documento:** `DOC-AUDIO-2026-4.2`
- **Título Oficial:** `Perfiles de Audio, 5 Presets Pro Incorporados, Calibración por Canal y Aplicación Atómica`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-08`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Audio Engineering Team & Tunner Studio Architect`

---

## 1. Resumen Ejecutivo (Executive Summary)
Esta especificación define la arquitectura de perfiles de audio en **Tunner Studio**, introduciendo `AudioProfilePresetEntity` con 5 configuraciones Pro de referencia (*Low-Latency Live*, *Studio Mastering 48kHz*, *Club DJ Dual-Output*, *Headphone Binaural Practice*, *Power Saver*), calibración individual por canal virtual (trim, pan, ancho estéreo, offset de latencia), serialización JSON robusta y transacciones atómicas con rollback en `StudioAudioDeviceMatrixService`.

---

## 2. Contexto del Problema y Justificación Teórica
Los entornos de audio profesional (directo, masterización, DJing, práctica con auriculares y ahorro energético) requieren configuraciones de búfer, muestreo, enrutamiento y ecualización radicalmente distintas. La ausencia de un sistema unificado de presets y calibración por canal obligaba a ajustes manuales repetitivos.

---

## 3. Especificación Funcional Detallada
- **REQ-01 (`AudioProfilePresetEntity`):** Entidad inmutable que encapsula buffer size, sample rate, master gain, EQ, dinámica, enrutamientos y calibraciones por canal.
- **REQ-02 (5 Presets Pro):**
  1. *Low-Latency Live* (64 frames, 48kHz, bypass EQ/comp, latencia mínima).
  2. *Studio Mastering 48kHz* (512 frames, 48kHz, EQ refinado, compresión óptica, limitador transparente).
  3. *Club DJ Dual-Output* (Enrutamiento split Deck A a Master y Deck B a Cue).
  4. *Headphone Binaural Practice* (Ancho estéreo ensanchado a 1.4, realce de agudos).
  5. *Power Saver* (1024 frames, 44.1kHz para optimizar CPU).
- **REQ-03 (Calibración por Canal):** `ChannelCalibrationEntity` soportando trim en dB, pan estéreo, ancho estéreo y offset de latencia.
- **REQ-04 (Atomicidad y Rollback):** `StudioAudioDeviceMatrixService.applyAudioProfilePreset()` aplica transaccionalmente el preset y restaura el estado anterior ante cualquier error.

---

## 4. Diseño Técnico y Arquitectura de la Solución
- **Capa de Dominio:** `lib/core/audio/domain/audio_profile_preset_entity.dart`.
- **Capa de Infraestructura:** `StudioAudioDeviceMatrixService` y `IStudioAudioDeviceMatrixService`.
- **Pruebas:** `test/core/audio/audio_profile_preset_and_matrix_test.dart`.
