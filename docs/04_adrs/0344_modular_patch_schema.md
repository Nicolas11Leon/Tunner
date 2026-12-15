# ADR 0344: Identidad y estado de patches

## Estado
Aceptado para revisión.

## Contexto
La carga recrea identificadores y pierde estado de rutas. Los presets disponen de un mapa de parámetros.

## Decisión
Guardar identificadores y estado de conexión como campos opcionales. Conservar el mapa de parámetros del módulo y los ajustes del afinador vinculado.

## Consecuencias
Los proyectos anteriores mantienen sus valores predeterminados. Las rutas inválidas se omiten al restaurar.
