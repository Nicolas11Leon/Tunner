# Especificación técnica: índice maestro de casos de uso

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-16`
- **Título Oficial:** Índice verificable de casos de uso
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Mantenedor del proyecto

## 1. Resumen Ejecutivo

El índice maestro facilita localizar las especificaciones de casos de uso almacenadas en `docs/02_use_cases/`. Debe reflejar los archivos que existen en el repositorio, no asumir una secuencia continua ni deducir casos ausentes.

El directorio contiene 307 archivos de especificación: 304 con prefijo numérico y tres con identificadores fuera del prefijo numérico (`UC-710`, `UC-715` y `UC-809`). Los identificadores duplicados y las discontinuidades históricas se muestran tal como están en el repositorio; el máximo numérico se calcula desde los archivos existentes y no implica continuidad.

## 2. Contexto del Problema y Justificación

### 2.1 Planteamiento del Problema

El índice anterior declaraba 271 especificaciones y omitía archivos existentes. Los huecos y duplicados de numeración hacen que contar solo por secuencia o confiar en el total previo produzca una referencia incompleta.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica: el artefacto es un catálogo documental y no define comportamiento musical, DSP ni procesamiento de audio.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Incluir una fila por cada archivo Markdown de caso de uso en el directorio, excluido el propio `README.md`.
- **REQ-02:** Enlazar cada fila al nombre de archivo relativo y existente.
- **REQ-03:** Usar el encabezado de primer nivel del archivo como título de enlace.
- **REQ-04:** Conservar identificadores duplicados y casos cuyos identificadores no formen parte de la secuencia numérica principal.
- **REQ-05:** Informar el número exacto de archivos catalogados y no inventar una entrada para números ausentes.

### 3.2 Casos de Borde y Condiciones de Error

- Deben aparecer ambos archivos con ID 100, 132 y 220 como filas distintas.
- El ID 267 no tiene archivo y no debe generar una fila ficticia.
- UC-715 tiene nombre de archivo no numérico inicial; se mantiene como identificador fuera de la secuencia principal.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

No aplica. No se alteran entidades, contratos ni reglas de negocio.

### 4.2 Capa de Infraestructura / Datos

No aplica. No se alteran fuentes de audio, almacenamiento ni dependencias.

### 4.3 Capa de Presentación

No aplica. El índice es documentación Markdown estática.

## 5. Criterios de Rendimiento y Benchmarking

No aplica. El cambio no participa en rutas de ejecución ni consumo de recursos en tiempo real.

## 6. Plan de Pruebas y Validación (QA)

- [x] Comparar cantidad de filas con cantidad de archivos Markdown de casos de uso.
- [x] Verificar que cada destino relativo del índice exista.
- [x] Confirmar que el conjunto de destinos coincida exactamente con los archivos fuente.
- [x] Ejecutar `git diff --check`.

## 7. Referencias Técnicas y Bibliografía

1. [Constitución del proyecto](../../AGENTS.md)
2. [Plantilla de documentación](../templates/plantilla_documentacion.md)
3. [Plantilla de plan de implementación](../templates/plantilla_plan_implementacion.md)
