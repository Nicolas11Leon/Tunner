# ADR 0360: Historial separado de afinación

## Estado
Propuesto

## Contexto
Las estadísticas por sesión crecen con el uso y no pertenecen a los ajustes.

## Decisión
Acumular métricas durante la captura y guardar hasta 200 sesiones en un JSON
independiente mediante un puerto de persistencia.

## Consecuencias
La ruta de audio no realiza E/S. Se requiere manejar errores de escritura
y validar los registros al leer.
