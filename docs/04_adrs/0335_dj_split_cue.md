# ADR 0335: Matriz Split-Cue en el grafo nativo

## Estado
Aceptado

## Contexto
La consola conserva selecciones de preescucha pero su salida nativa no aplica la matriz dividida.

## Decisión
Publicar una máscara de pistas y el estado Split-Cue al motor. Tomar la preescucha después de los efectos de pista y antes del fader. Aplicar la matriz a la salida física después de procesar el master y conservar la captura del master original.

## Consecuencias
Una única pareja estéreo ofrece dos señales mono. El callback usa memoria acotada. La separación requiere una salida estéreo y disponibilidad del motor nativo.
