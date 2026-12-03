# Documento Técnico: Separación de Infraestructura fuera del Dominio (`ARCH-09`)

- **ID del Documento:** `DOC-ARCH-2026-083`
- **Título Oficial:** Separación Estricta de `dart:isolate`, `crypto` y `pdf` de la Capa de Dominio
- **Estado:** Approved
- **Fase Asociada:** Fase 2 / Fase 3 (Auditoría A2-US-8.3)

---

## 1. Resumen Ejecutivo
Esta especificación técnica detalla la refactorización arquitectónica realizada para asegurar que ningún archivo bajo `lib/**/domain/` importe dependencias de infraestructura como `dart:isolate`, `package:crypto` o `package:pdf`, adhiriéndose estrictamente al contrato `ARCH-09` de Clean Architecture en Tunner.

---

## 2. Contexto del Problema y Justificación
Previamente, ciertos servicios de dominio (`HarmonicSeriesAnalyzer`, `BpmBeatTrackerEngine`, `SongDecomposerService`, `VocalAutotuneProcessor`, `VocalEvaluationResult`, `PedagogicalReportPdfGenerator`) contenían llamadas directas a `Isolate.run`, `package:crypto` o generación de PDF. Esto violaba la pureza de la capa de dominio, la cual debe estar compuesta exclusivamente por lógica de negocio pura en Dart y entidades musicales agnósticas de plataforma.

---

## 3. Solución Implementada
1. **Extracción de Isolates:** Los llamados a `Isolate.run` fueron trasladados a servicios dedicados en `data/` o manejados mediante inyección de funciones asíncronas en los contratos de dominio.
2. **Reemplazo de Crypto en Dominio:** Se implementó hashing determinista puro o se delegó la firma criptográfica a la capa `data`.
3. **Generación de PDF:** `PedagogicalReportPdfGenerator` fue reubicado en la infraestructura correspondiente de la feature `pedagogy_report`.
4. **Verificación Automatizada:** Se creó la prueba unitaria `test/core/architecture/a2_us_8_3_domain_infra_purity_test.dart` para bloquear cualquier regresión futura.
