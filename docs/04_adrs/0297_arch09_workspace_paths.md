# ADR-0297: rutas lógicas uniformes para el workspace

- **Estado:** Accepted
- **Fecha:** 2026-12-13
- **Dominio:** Core File System

## Contexto
`StudioFileSystemRepository` ya expone operaciones asíncronas, pero los adaptadores local y memoria canonicalizan de forma diferente. Los nodos del árbol usan rutas virtuales con `/` inicial, mientras algunos callers pasan rutas sin barra. El root físico se configura por separado.

## Decisión
1. Mantener todas las operaciones de repositorio asíncronas con `Future`.
2. Tratar los parámetros como rutas del espacio virtual del workspace; el `/` inicial es un marcador lógico y nunca una ruta absoluta del host.
3. Centralizar canonicalización y validación en un value object puro del dominio.
4. Mantener el root físico solo en el adaptador y resolver allí las rutas canonicalizadas bajo la guardia de confinamiento existente.
5. Aplicar las mismas claves canonicalizadas en el adaptador en memoria.

## Consecuencias
- **Positivas:** reduce diferencias entre producción y pruebas, y elimina la ambigüedad de pasar una ruta del host por una operación relativa.
- **Negativas:** callers que dependan de semántica física deberán pasar por la configuración del adaptador o un puerto explícito.
- **Riesgos:** canonicalizar separadores puede cambiar la presentación de rutas duplicadas; el formato devuelto se mantiene como ruta virtual con `/` inicial.
