# DOC-UX-2026-04 — Búsqueda de comandos

- Estado: Review
- Fecha de creación: 2026-12-15
- Última modificación: 2026-12-15
- Fase: Global
- Autor: Equipo Tunner

## 1. Resumen ejecutivo
La paleta global encuentra comandos con palabras parciales, acentos omitidos y errores de escritura pequeños.

## 2. Contexto y fundamento
La búsqueda literal pierde resultados cuando se omiten acentos o se intercambian letras. Se normalizan caracteres españoles y se mide la distancia de edición con transposiciones adyacentes.

## 3. Especificación
- REQ-01: Priorizar coincidencias exactas y prefijos.
- REQ-02: Admitir errores pequeños y consultas de varias palabras.
- REQ-03: Conservar filtros de categoría y navegación con teclado.
- Una consulta vacía conserva el orden original.

## 4. Diseño
La función pura de ranking recibe campos de cada comando. La presentación almacena resultados mientras no cambien consulta, categoría o catálogo.

## 5. Rendimiento
La distancia se calcula sobre palabras cortas y con diferencia de longitud limitada.

## 6. Validación
Probar acentos, transposiciones, orden, categorías y ejecución del resultado seleccionado.

## 7. Referencias
Distancia de edición de Damerau con transposición adyacente.
