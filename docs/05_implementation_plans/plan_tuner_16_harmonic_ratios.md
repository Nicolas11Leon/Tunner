# Metadatos del Plan

- **ID:** PLAN-GLOBAL-TUNER16-2026-01
- **Título:** Mostrar amplitudes respecto de H1
- **Fase:** Global
- **Estado:** En Progreso
- **ADR:** N/A; se mantiene la arquitectura de telemetría.
- **Documento:** [Especificación](../03_technical_specifications/DOC_TUNER_16_HARMONIC_RATIOS.md)

## 1. Alcance
Añadir relaciones respecto de la fundamental en el laboratorio acústico. Mantener la escala de barras existente.

## 2. Dependencias
Dart y Flutter existentes; sin dependencias nativas nuevas. El cociente es una operación por parcial.

## 3. Ejecución
1. Usar amplitudes normalizadas del analizador y comprobar la referencia.
2. Presentar el porcentaje junto a cada parcial y su descripción accesible.
3. Verificar señal dominante, ausencia de señal y visualización.

## 4. Reversión
Revertir el commit de presentación y sus pruebas; no hay migración de datos.

## 5. Aceptación
- [ ] H1 representa 100% cuando existe señal.
- [ ] Un parcial mayor que H1 puede superar 100%.
- [ ] Pruebas y análisis en verde.
