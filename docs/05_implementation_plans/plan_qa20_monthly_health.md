# PLAN-GLOBAL-QA20-2026-001 — Informe mensual

- Fase: Fase 4
- Estado: En progreso
- ADR: N/A; reutiliza la infraestructura de análisis existente.
- Documento funcional: [Especificación](../03_technical_specifications/qa20_monthly_health.md)

## 1. Alcance
Generar un informe mensual de LOC, cobertura, deuda SCC e incidencias abiertas. Incluye flujo, herramienta y pruebas; excluye cambios en la aplicación.

## 2. Dependencias
Dart y Flutter fijados por el proyecto; GitHub Actions y su token de lectura. Sin dependencias de audio.

## 3. Ejecución
1. Definir métricas y formato determinista.
2. Reutilizar el analizador de imports y leer LCOV.
3. Publicar resumen y artefacto con el total de issues.
4. Validar casos límite y ejecutar el flujo en CI. Dominio y UI no cambian.

## 4. Rollback
Revertir el commit del flujo y la herramienta; no modifica datos del usuario.

## 5. Aceptación
- [ ] Métricas verificadas con entradas controladas.
- [ ] Flujo programado y manual con permisos mínimos.
- [ ] Análisis y pruebas de CI en verde.
