# Documentación Técnica: Migración Selectiva de Watch en Modales y Pantallas (A2-US-1.3 / Issue #312)

- **ID del Documento:** `DOC-ARCH-2026-0312`
- **Título Oficial:** Arquitectura de Reactividad Selectiva y Supresión de Rebuilds Redundantes en Tunner
- **Estado:** Approved
- **Fecha de Creación:** 2026-11-30
- **Fase Asociada:** Fase 2 / Post-v1.0 Hardening (UI-15)
- **Autor / Revisor Principal:** Subagente de Auditoría v2 y Migración UI

---

## 1. Resumen Ejecutivo
Este documento detalla la refactorización arquitectónica para resolver el hallazgo `UI-15` de la auditoría forense v2. Se migraron los modales y pantallas críticos que utilizaban `context.watch<TunerViewModel>()` hacia un modelo de observación granular mediante `context.select` y llamadas directas de acción con `context.read<TunerViewModel>()`. Esto elimina la cascada de reconstrucciones impulsada por el búfer de audio (~43 Hz).

---

## 2. Contexto del Problema y Justificación Teórica
El uso indiscriminado de `context.watch<TunerViewModel>()` en componentes complejos y modales provocaba que cualquier notificación emitida por el ViewModel (incluyendo telemetría acústica y niveles RMS por frame) forzara un redibujado completo del árbol de widgets descendiente, degradando los fotogramas por segundo (jank).

---

## 3. Especificación Funcional y Técnica
- **REQ-01:** Ningún modal o pantalla en el alcance definido debe suscribirse al ViewModel completo mediante `context.watch`.
- **REQ-02:** Los componentes deben consumir únicamente los campos específicos necesarios mediante `context.select` o comparaciones basadas en records inmutables.
- **REQ-03:** Las invocaciones de métodos de mutación deben realizarse estrictamente a través de `context.read<TunerViewModel>()`.

---

## 4. Plan de Pruebas y Validación (QA)
- Verificación estática automatizada en pruebas de widgets que inspecciona el código fuente y comprueba el conteo exacto de reconstrucciones (`buildCount`).
- Ejecución exitosa de la suite de pruebas y análisis estricto en modo `strict`.
