# DOC-TUNER-2026-20: Tema Stage High Contrast

- Estado: Review
- Fecha: 2026-12-15
- Fase: 1
- Autor: Equipo Tunner

## 1. Resumen
Un preset de escenario aumenta la legibilidad del afinador en entornos oscuros.

## 2. Contexto
El contraste se calcula como (L mayor + 0.05)/(L menor + 0.05), usando
luminancia relativa sRGB. Blanco y negro ofrecen 21:1.

## 3. Requisitos
- REQ-01: preset seleccionable y persistente.
- REQ-02: texto principal de alto contraste y lectura ampliada de nota y frecuencia.
- REQ-03: mantener etiquetas de estado además del color.

## 4. Diseño
Se amplía el catálogo de paletas existente y se adapta el visor esencial.
No se alteran las capas de audio.

## 5. Rendimiento
La selección cambia estilos; no añade trabajo al procesamiento de audio.

## 6. Validación
Comprobar contraste de colores, resolución por ID y pruebas del visor.

## 7. Referencias
WCAG 2.2, contraste mínimo: https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum.html
