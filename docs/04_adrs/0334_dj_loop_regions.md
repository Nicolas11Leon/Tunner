# ADR-0334 — Regiones de bucle locales
## Estado
Aceptado.
## Contexto
Los saltos desde el temporizador visual son demasiado lentos para bucles cortos.
## Decisión
Expresar regiones en frames y repetirlas en el motor local. Mantener el reloj visual para la posición y para canales sin regiones nativas.
## Consecuencias
Los cambios en streaming requieren vaciar datos prefetched mediante el mecanismo de seek existente. El roll conserva una posición temporal independiente.

La carga de pistas se mantiene en una unidad privada `part` del servicio para respetar el límite de 700 líneas al combinar loops y Split Cue. Ambas unidades se registran en la prueba de arquitectura.
