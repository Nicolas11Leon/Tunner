# PLAN-GLOBAL-UX14-2026-868 — Asistente de audio

- Fase: Fase 4
- Estado: En Progreso
- ADR relacionado: N/A; se reutilizan contratos y servicios existentes.
- Documento funcional: ../03_technical_specifications/ux14_audio_onboarding.md

## 1. Alcance y objetivos
### 1.1 Objetivo
Guiar la configuración inicial de audio y recordar su conclusión.
### 1.2 Límites
Incluye selección de dispositivos, perfil, persistencia y reapertura. Excluye cambios al motor de audio.

## 2. Dependencias y tecnologías
Dart y Flutter del proyecto, matriz de audio y persistencia local existentes. No se añaden dependencias nativas ni trabajo al hilo de audio.

## 3. Ejecución
1. Definir contrato de estado y adaptador local.
2. Integrar la matriz existente y el registro de finalización.
3. Construir tres pasos accesibles y enlazar preferencias.
4. Validar navegación, errores, persistencia y regresión.

## 4. Rollback
Revertir el commit de integración para retirar la guía; su archivo local es independiente de las preferencias de audio.

## 5. Criterios de aceptación
- [ ] Tres pasos operativos con selección real.
- [ ] Finalización y omisión persistentes; reapertura disponible.
- [ ] Análisis, pruebas y controles de CI correctos.
- [ ] Documentación y caso de uso actualizados.
