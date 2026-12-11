# DOC-NOTATION-16-CI · Deuda delimitada de archivos `part`

Fase 3 · Review · 2026-12-11 · Codex

## 1. Resumen ejecutivo

El refactor de pintura SMuFL divide un painter en nueve unidades Dart con `part of`, lo que mantiene privados los detalles internos compartidos. El test global de ARCH-2 se ajusta para registrar esas rutas como deuda conocida y detectar cualquier nueva unidad fuera de ellas.

## 2. Contexto y justificación

La extracción mantiene el acceso a miembros privados mediante la biblioteca Dart compartida. Reemplazarla ahora por APIs públicas ampliaría la superficie interna y exigiría una refactorización distinta. La prueba original escaneaba todo `lib/` y exigía cero directivas, por lo que se volvió incompatible con el propio cambio que valida la separación del pintor.

## 3. Especificación verificable

- **REQ-01:** La prueba permite solo nueve rutas `part` explícitas bajo `features/sheet_music/presentation` y `smufl`.
- **REQ-02:** Cualquier ruta `part` en otro módulo continúa causando fallo.
- **REQ-03:** No se cambia el painter ni su caché por esta corrección.

## 4. Diseño técnico

El test recorre `lib/`, construye `unexpectedPartFiles` excluyendo el conjunto documentado y exige que la lista quede vacía. La lista tiene la misma longitud que las nueve unidades de la extracción de NOTATION-16. No se modifica arquitectura de producción ni se requiere ADR.

## 5. Rendimiento

El recorrido solo ocurre en pruebas y su coste es lineal en cantidad de archivos fuente.

## 6. Validación

- `test/features/tuner/arch_2_viewmodel_decomposition_test.dart`
- `test/features/sheet_music/notation_16_glyph_lru_test.dart`
- `git diff --check`

## 7. Referencias

- `test/features/tuner/arch_2_viewmodel_decomposition_test.dart`
- `docs/03_technical_specifications/notation_16_cache_glifos.md`
