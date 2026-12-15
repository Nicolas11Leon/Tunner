# ADR 0358: Refinamiento espectral para tonos con ruido

## Estado
Propuesto

## Contexto
La interpolación NSDF supera un cent en diez casos reproducibles del corpus
con ruido blanco a -30 dB. Los tonos reales requieren referencias independientes.

## Decisión
Conservar MPM como estimador inicial. Para ventanas largas y claridad alta,
ajustar localmente una senoide con término DC mediante mínimos cuadrados
ponderados por Hann. Interpolar log E en tres frecuencias y repetir el ajuste
por debajo de 100 Hz. Separar NSDF y refinamiento en partes de la misma
biblioteca Dart para mantener los archivos dentro del límite de tamaño.

## Consecuencias
El corpus pasa sin omisiones. El trabajo adicional es lineal en N y aumenta
el coste de la ruta refinada; el spike registra mediciones AOT y la necesidad
de medir equipos móviles. La API pública se conserva.
