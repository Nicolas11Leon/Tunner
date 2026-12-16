# PLAN-GLOBAL-QA-2026-03 — Resiliencia de ajustes persistidos

- **Fase:** Global
- **Estado:** En progreso
- **ADR relacionado:** N/A; solo pruebas del contrato existente.
- **Documento funcional:** [Especificación](../03_technical_specifications/qa01_domain_persistence_resilience_03.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Cubrir ramas de restauración y tolerancia a corrupción de `AppUserSettingsEntity` para avanzar el objetivo de cobertura de #810.

### 1.2 Límites

- **Incluido:** pruebas unitarias de mapas/JSON válidos e inválidos y diagnóstico de entradas corruptas.
- **Excluido:** cambios a código de producto, dependencias, almacenamiento en disco y arquitectura.

## 2. Dependencias y tecnologías

Se usan Dart, Flutter y `flutter_test` existentes. No se añaden paquetes ni FFI y no hay impacto en el hilo UI de producción.

## 3. Ejecución

1. Añadir casos de límites numéricos, alias de compatibilidad, mapa mixto y colecciones corruptas.
2. Verificar fallos de raíz JSON y parseo sintáctico.
3. Ejecutar pruebas dirigidas y análisis estático; confirmar el incremento real con cobertura de CI.

## 4. Rollback

Revertir el commit de documentación y pruebas de esta tranche; no modifica datos ni formatos.

## 5. Criterios de aceptación

- Todos los casos añadidos pasan y `flutter analyze --no-pub` no introduce incidencias.
- CI de PR y secret scan pasan.
- #810 permanece abierta hasta medir cobertura combinada `core/features` igual o superior al 90 %.
