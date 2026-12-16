# Búsqueda y etiquetas de la bóveda

- ID: DOC-VAULT-2026-006
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor: Mantenimiento Tunner

## 1. Resumen ejecutivo
La búsqueda combina texto y metadatos musicales. Las etiquetas editadas se conservan en el catálogo existente.

## 2. Contexto y fundamento
El catálogo contiene BPM, clave Camelot, duración en milisegundos y etiquetas. La consulta expresa duración en segundos para facilitar su entrada.

## 3. Especificación funcional
- REQ-01: combinar texto con `bpm:`, `key:` y `dur:`; admitir valores y rangos inclusivos para números.
- REQ-02: editar etiquetas separadas por comas, sin vacíos ni duplicados.
- REQ-03: mantener el filtro por tipo y restaurar etiquetas desde el catálogo.
- Un criterio reconocido inválido no produce coincidencias. Cancelar no guarda cambios.

## 4. Diseño técnico
El dominio interpreta y evalúa consultas sin I/O. El ViewModel conserva la consulta interpretada y usa la persistencia de catálogo existente. La interfaz ofrece ejemplos de sintaxis y un diálogo de etiquetas.

## 5. Rendimiento
La consulta se interpreta al cambiar el texto. Filtrar recorre los activos sin decodificar audio ni acceder a disco.

## 6. Validación
Pruebas de valores, rangos, criterios inválidos, etiquetas y serialización; análisis y pruebas de interfaz.

## 7. Referencias
- [Caso de uso](../02_use_cases/867_uc_vault06_busqueda_etiquetas.md)
- [Plan](../05_implementation_plans/plan_vault06_metadata_search.md)
