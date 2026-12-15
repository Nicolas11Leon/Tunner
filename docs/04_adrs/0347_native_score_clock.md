# ADR 0347: Reloj visual del secuenciador

## Estado
Aceptado.
## Contexto
La partitura usa un temporizador Dart separado del secuenciador de audio.
## Decisión
Inyectar el contrato del secuenciador y proyectar su instantánea a posición musical. Mantener el reloj local si no hay motor nativo.
## Consecuencias
El cursor comparte el transporte. La precisión física depende del tamaño de bloque y la frecuencia de pantalla.
