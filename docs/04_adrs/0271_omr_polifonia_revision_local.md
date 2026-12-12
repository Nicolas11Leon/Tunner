# ADR-0271: polifonía OMR y revisión local inmutable

- **Estado:** Accepted
- **Fecha:** 2026-12-12
- **Dominio:** Universal Importer / OMR

## Contexto
El OMR geométrico actual detecta pentagramas independientemente y reconstruye notas secuencialmente. El modelo admite `staff` y `voice`, pero la medida contiene una sola clave; combinar staves sin cambiar esa representación puede perder semántica. Se requiere personalización sin red y corrección sin mutar el documento fuente.

## Decisión
1. Mantener el análisis offline y determinista; no añadir un motor externo ni modelo remoto en esta entrega.
2. Introducir agrupación conservadora según alineación de compases/conectores y opciones explícitas; la distancia vertical sola no agrupa.
3. Asegurar que la representación conserva metadata por staff antes de combinar compases con claves diferentes.
4. Representar la confianza como puntuación heurística acompañada por razones observables; no llamarla probabilidad calibrada.
5. Crear una sesión de revisión que conserva la entrada y la salida inicial de forma inmutable y produce una copia corregida.
6. Persistir ajustes localmente con saneamiento y retrocompatibilidad; nunca guardar documentos importados como preferencias.

## Consecuencias
- **Positivas:** reproduce simultaneidad, evita fusiones geométricas frágiles, da control al usuario y permite auditoría del antes/después.
- **Negativas:** metadatos por staff pueden exigir ampliar serialización y consumidores de `MeasureEntity`; baja confianza necesitará calibración futura con corpus real.
- **Riesgos:** la extracción actual del PDF puede carecer de conectores; el fallback será conservar staves independientes y permitir corrección explícita.


## Validación
Aceptado para esta entrega: análisis estático limpio, 148 pruebas del importador y 7 pruebas de arquitectura/Tarjan pasan. Los archivos `vector_omr_engine.dart` y `vector_omr_engine_analysis.dart` se registraron explícitamente en la allowlist de `part/part of` para no dejar deuda implícita.
