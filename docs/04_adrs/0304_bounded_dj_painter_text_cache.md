# ADR-0304: Cache LRU de layouts tipográficos y propiedad de repaint en consola DJ

- **Estado:** Accepted
- **Fecha:** 2026-12-13
- **Contexto:** #552 y #792 identifican layouts de texto repetidos dentro de tres painters, repaint incondicional de controles y boundaries faltantes en pro/split. `TextPainter` retiene recursos de párrafo y requiere disposal explícito cuando su vida es persistente.
- **Decisión:** conservar hasta 64 `TextPainter` por widget en un cache LRU propiedad de un `State`; la clave contiene texto, estilo y dirección. Evictar con `dispose()` y liberar el resto al desmontar. Pasar snapshots inmutables a painters y comparar las entradas que afectan el dibujo en `shouldRepaint`. Insertar boundaries solo en seams de repaint sin aislamiento existente.
- **Consecuencias:** los repaints estables omiten trabajo y los layouts repetidos se reutilizan, con memoria acotada y ciclo de vida explícito. Cada cache no es compartido entre widgets ni isolates. Un límite de widget adicional agrega una display list; se restringe a pro/split donde canvas y entorno cambian a distintas frecuencias. Si cambian fuentes tipográficas, el estilo participa en la clave y evita hit incompatibles.
- **Alternativas consideradas:** cache global estático (rechazado por vida de recurso ambigua y retención entre pantallas); crear painter en cada frame (actual, layout repetido); añadir boundary a todo `CustomPaint` (rechazado por costo y redundancia).
