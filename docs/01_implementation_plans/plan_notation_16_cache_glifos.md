# Plan NOTATION-16: caché de glifos y separación del pintor

- **ID:** PLAN-FASE3-NOTATION-2026-712; **Fase:** 3; **Estado:** En progreso.
- **ADR:** N/A; refactorización local sin cambio de arquitectura o dependencias.
- **Documento funcional:** [Especificación](../03_technical_specifications/notation_16_cache_glifos.md).

## 1. Alcance y objetivos
Separar geometría, pintura y almacenamiento de glifos del pintor y sustituir la política FIFO por LRU acotada. Mantener contratos públicos y geometría. Fuera de alcance: cambiar tipografía o reglas musicales.

## 2. Dependencias y tecnología
SDK Flutter ya fijado por el proyecto. Sin nuevas dependencias, FFI ni carga de audio.

## 3. Ejecución
1. Dominio y datos: sin cambios.
2. Presentación: extraer componentes de geometría y pintura; mantener API pública; implementar LRU con liberación de recursos al expulsar.
3. QA: verificar reutilización, orden de expulsión, límites y pintura; ejecutar análisis y regresiones dirigidas.

## 4. Rollback
Base `4ce967ee9e385bec30f0851d17cd65dcb9ed114f`; revertir el commit de la funcionalidad.

## 5. Aceptación
LRU realmente acotada, recursos liberados, pruebas y análisis satisfactorios, archivos divididos y aprobación del mantenedor antes del merge.
