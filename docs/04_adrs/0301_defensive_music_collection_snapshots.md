# ADR-0301: snapshots defensivos para colecciones de entidades musicales

- **Estado:** Aceptado
- **Contexto:** `SongPackage` y `HierarchicalScore` guardan listas y mapas mutables por referencia. El aliasado continúa dentro de `MeasureEntity`, signaturas aditivas y entidades de acordes, por lo que el estado publicado puede cambiar desde fuera.
- **Decisión:** usar snapshots superficiales no modificables para toda colección propia en el grafo cubierto por DOC-ARCH-13. Se retira `const` de los constructores que aceptan esas colecciones, porque Dart no permite copiar una lista/mapa arbitrario dentro de un constructor `const`. Se mantienen `const` los constructores escalares que pueden garantizar el contrato.
- **Consecuencias:** construcción/copia paga O(n) tiempo y referencias, fuera del callback de audio. Se evitan cambios por alias externo sin cambiar el esquema serializado. Se deben actualizar call sites `const` y mantener pruebas de roundtrip. Las rutinas de decodificación MIDI se extraen en mixins internos para mantener bajo 700 LOC las fuentes afectadas sin alterar la API pública.
- **Alternativas consideradas:** conservar `const` y confiar en que todo llamador entregue colecciones inmutables; se rechaza como garantía insuficiente porque el constructor no puede verificar ni congelar esas entradas.
