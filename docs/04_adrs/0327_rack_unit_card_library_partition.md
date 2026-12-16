# ADR 0327: Particion de la biblioteca de RackUnitCard

- **Estado:** Aprobado
- **Fecha:** 2026-12-14
- **Dominio:** Modular Rack / Presentation

## Contexto y Problema

`rack_unit_card.dart` contiene el encabezado de la tarjeta, interacciones del rack y todas las subvistas de los tipos de modulo. Con 1.692 lineas antes de esta tranche, supera el limite de 700 LOC por archivo establecido por la constitucion del proyecto. Cualquier correccion de producto en esa unidad queda bloqueada por el gate de LOC aunque el cambio sea pequeno. En esta tranche se encontro que redimensionar la ventana flotante hasta el maximo podia dejarla fuera del viewport, y la correccion requiere editar esa implementacion.

## Decision

Conservar `RackUnitCard` y su API publica en `rack_unit_card.dart`; mover los metodos privados de contenido de modulos a dos archivos `part` de la misma library. Las extensions privadas sobre `RackUnitCard` mantienen el acceso a estado y metodos privados sin introducir nuevas dependencias ni cambiar consumidores. Mantener cada archivo Dart por debajo de 700 lineas. Corregir el redimensionado para volver a limitar la posicion de la ventana segun su nuevo tamano y los limites del viewport.

## Consecuencias

- **Positivas:** el archivo principal queda bajo el limite LOC; las vistas de modulos quedan agrupadas en unidades menores; la ventana conserva sus limites al redimensionarse.
- **Negativas / Compromisos:** la implementacion usa `part` y extensiones privadas, por lo que las partes requieren mantenerse dentro de la misma library; cambios futuros deben preservar esa relacion.
- No cambian tipos publicos, estado del view model ni dependencias entre capas.

## Verificacion

- Pruebas de interaccion y enlace DSP de `RackUnitCard`.
- `flutter analyze --no-pub --no-fatal-infos`.
- `scripts/check_loc_limit.py --base origin/qa --head HEAD`.
- CI completa antes de fusionar la tranche.
