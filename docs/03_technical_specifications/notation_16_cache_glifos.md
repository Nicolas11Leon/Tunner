# Caché y separación del pintor de partituras

- **ID:** DOC-NOTATION-2026-712; **Estado:** Draft; **Fecha:** 2026-12-11; **Fase:** 3; **Autor:** Codex.

## 1. Resumen ejecutivo
Evitar relayout repetido de glifos con las mismas propiedades y limitar la memoria retenida. Separar el trazado y geometría para facilitar mantenimiento.

## 2. Contexto y fundamento
`TextPainter.layout` calcula posiciones de glifos; cada entrada requiere texto, fuente, tamaño, color y peso para preservar aspecto. [Flutter](https://api.flutter.dev/flutter/painting/TextPainter-class.html) exige liberar los pintores persistidos cuando ya no se utilizan. Los glifos SMuFL se disponen una vez a escala canónica y el lienzo aplica la escala del pentagrama; así el zoom reutiliza la geometría tipográfica. Los demás textos conservan tamaños exactos y requieren un layout por tamaño distinto.

## 3. Especificación funcional
- REQ-01: un acceso válido reutiliza el objeto y actualiza su recencia.
- REQ-02: la caché de texto no excede 256 entradas y la SMuFL no excede 512 entradas y una expulsión libera el recurso.
- REQ-03: conservar geometría y API públicas; la carga de fuentes no debe dejar glifos obsoletos.
- Bordes: cambios de estilo generan claves distintas; limpiar la caché libera todas las entradas.

## 4. Diseño técnico
Sin cambios en dominio ni datos. Presentación usa una tabla ordenada por inserción, con extracción/reinserción al acceder y expulsión del primer elemento. La caché SMuFL también actualiza la recencia y libera entradas expulsadas. La representación de geometría, cálculo y trazado se separa en archivos con la misma biblioteca para mantener privacidad de los detalles.

## 5. Rendimiento
Acceso y expulsión amortizados O(1); memoria O(256 + 512), independientemente del número de escalas visitadas. Sin bucles de espera ni cambios en el hilo de audio. La fluidez real depende de la plataforma y requiere perfilado en dispositivo.

## 6. Validación
Pruebas de recencia, límite, estilos, invalidación de fuente y regresiones geométricas; `flutter analyze --no-pub`. Perfilado en dispositivo queda pendiente.

## 7. Referencias
[TextPainter](https://api.flutter.dev/flutter/painting/TextPainter-class.html), [dispose](https://api.flutter.dev/flutter/painting/TextPainter/dispose.html) y [layout](https://api.flutter.dev/flutter/painting/TextPainter/layout.html).
