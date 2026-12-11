# Plan QA-17: actualización del índice maestro de ADR

- **ID del Plan:** `PLAN-GLOBAL-QA-2026-017`
- **Título de la Implementación:** Actualización del índice maestro de ADR existentes
- **Fase del Proyecto:** Global
- **Estado:** Completado
- **ADR Relacionado:** N/A; este cambio no adopta ni modifica decisiones de arquitectura.
- **Documento Funcional Base:** [Especificación técnica del índice maestro](../03_technical_specifications/DOC-QA-2026-017-indice-maestro-adrs.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Actualizar `docs/04_adrs/README.md` para reflejar los ADR numerados que existen en el repositorio, incluyendo ADR-0290, y evitar que el índice presente una secuencia continua inexistente.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Índice, enlaces relativos, cobertura declarada y esta documentación del trabajo.
- **Excluido (Out-of-Scope):** Cambios al contenido o numeración de ADR fuente, código de producto, nuevas decisiones arquitectónicas y casos de uso.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** No aplica; no se añaden dependencias ni se ejecuta código de producto.
- **Riesgo Tecnológico:** No introduce FFI ni dependencias nativas. No afecta al rendimiento de la aplicación.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

1. Inspeccionar los archivos ADR numerados y las entradas actuales del índice.
2. Corregir cobertura/etiquetas inconsistentes y añadir el enlace al ADR-0290 existente.
3. Validar que cada enlace resuelve y que el conteo coincide con los archivos numerados.
4. Revisar diff y whitespace. No se requieren pruebas de aplicación porque no hay cambios de runtime.

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** Commit base de la rama del issue.
- **Mitigación Inmediata:** Revertir el commit de este cambio documental; no hay migraciones ni estado de ejecución.

## 5. Criterios de Aceptación (Definition of Done)

- [x] El índice enlaza ADR-0290 y declara correctamente los archivos disponibles y los huecos.
- [x] Todos los enlaces relativos del índice resuelven a archivos existentes.
- [x] El número de entradas coincide con el número de ADR numerados presentes.
- [x] Documentación técnica y plan redactados; no aplica ADR ni caso de uso por tratarse de una actualización de índice.
