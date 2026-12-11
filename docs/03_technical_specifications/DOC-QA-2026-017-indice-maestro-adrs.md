# Especificación técnica: índice maestro de ADR

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-017`
- **Título Oficial:** Índice maestro de Architecture Decision Records
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-11
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Tunner Core Team

## 1. Resumen Ejecutivo (Executive Summary)

El índice de `docs/04_adrs/README.md` sirve como navegación cronológica de los Architecture Decision Records versionados en el directorio. Esta especificación fija como fuente de verdad los archivos ADR numerados que existen en el repositorio y requiere que cada enlace del índice apunte a uno de ellos.

La secuencia actual contiene 285 archivos numerados entre ADR-0001 y ADR-0290. Los números ausentes son huecos del inventario; el máximo no debe interpretarse como una serie continua.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El índice declaraba cobertura solo hasta ADR-0284 y omitía ADR-0290. También presentaba una etiqueta duplicada para ADR-0221. Una cobertura basada únicamente en un rango podía sugerir que existían documentos que no están presentes.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica: es un documento de navegación y catálogo, sin comportamiento musical, acústico ni matemático.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Cada entrada numerada debe enlazar a un archivo ADR existente en `docs/04_adrs/`.
- **REQ-02:** El ID mostrado debe corresponder al prefijo numérico del nombre de archivo, aun si el título histórico dentro del ADR usa otro número.
- **REQ-03:** La cobertura debe declarar el número de registros reales y el máximo disponible sin afirmar continuidad cuando haya huecos.

### 3.2 Casos de Borde y Condiciones de Error

- Los huecos de numeración no se rellenan con entradas inventadas.
- Los archivos Markdown auxiliares sin prefijo numérico de cuatro dígitos no se cuentan como ADR numerados en el resumen de cobertura.
- Un enlace a archivo inexistente constituye un error de validación.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

No aplica; no se modifica el dominio ni código Dart.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

No aplica; no se modifica infraestructura ni persistencia de producto. La validación es una inspección del sistema de archivos del repositorio.

### 4.3 Capa de Presentación (Presentation Layer)

No aplica; no se modifica la interfaz de usuario. El índice Markdown es documentación para contribuyentes.

## 5. Criterios de Rendimiento y Benchmarking

No aplica: no hay ejecución en tiempo de aplicación, procesamiento de audio, uso de memoria ni impacto en latencia.

## 6. Plan de Pruebas y Validación (QA)

- [x] Comparar el número de enlaces del índice con los ADR numerados existentes.
- [x] Resolver cada enlace relativo desde `docs/04_adrs/README.md`.
- [x] Comprobar el ID de cada entrada frente al prefijo numérico del archivo enlazado.

## 7. Referencias Técnicas y Bibliografía

1. [Índice maestro de ADR](../04_adrs/README.md).
2. [Plan QA-17](../03_plans/plan_qa17_indice_maestro_adrs.md).
