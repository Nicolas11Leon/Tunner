# Technical Specification: Consulta, Validación Musical y Render Asíncrono (#365)

## Metadatos del Documento
- **ID del Documento:** `DOC-NOTATION-2026-067`
- **Título Oficial:** Especificación Técnica: Consulta Paginada, Validación de 4 Pilares y Render Asíncrono con Resource Links
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-03
- **Fase Asociada:** Fase 6 / Audit 2 (Story #365)

---

## 1. Resumen Ejecutivo
Esta especificación técnica detalla la arquitectura y los contratos de las herramientas MCP `tunner_score_query`, `tunner_score_validate` y `tunner_render` en el módulo `NotationEditorMcpModule`.

---

## 2. Especificación Funcional y Contratos de Herramientas

### 2.1 `tunner_score_query`
- **Propósito:** Consulta paginada y multiformato de la partitura activa.
- **Parámetros de Entrada:**
  - `format` (`string`, opcional): `json_compact`, `abc`, `roman_analysis`.
  - `startMeasure` / `offset` (`integer`, >= 0).
  - `measureCount` / `limit` (`integer`, >= 1).
- **Salida:** Datos estructurados según el formato solicitado.

### 2.2 `tunner_score_validate`
- **Propósito:** Validación en 4 pilares musicales (`meter`, `ranges`, `voice_leading`, `spelling`).
- **Parámetros de Entrada:**
  - `measureIndex` (`integer`, opcional).
  - `checkMeter`, `checkRanges`, `checkVoiceLeading`, `checkSpelling` (`boolean`).
- **Salida:** `isValidScore`, `checkedMeasures`, desglose por pilar e historial de incidencias.

### 2.3 `tunner_render`
- **Propósito:** Renderizado asíncrono con selección de instrumentos GM y retorno de enlaces a recursos (`resource_link`).
- **Parámetros de Entrada:**
  - `targets` (`array` de `string`: `wav`, `stems`, `midi`, `pdf`, `musicxml`, `abc`).
  - `instrumentMap` (`object`, mapeo de parte a instrumento GM 0-127).
  - `outputPath` (`string`).
- **Salida:** JSON con rutas generadas y colección de `resource_link` con `mimeType` correcto (`audio/wav`, `audio/midi`, `application/pdf`, `application/vnd.recordare.musicxml+xml`, `text/vnd.abc`).

---

## 3. Integración en Toolsets
Ambas herramientas están plenamente integradas tanto en el perfil completo (`toolset == 'all'`) como en el perfil enfocado de composición (`toolset == 'composition'`).
