# TUNER-21: Refinamiento de tono con ruido

## Contexto
Al habilitar el corpus sin omisiones aparecen diez casos de seno con ruido
blanco a -30 dB que superan 1 cent con la interpolación NSDF original.

## Método
Para tonos de alta claridad se ajusta una senoide y una constante mediante
mínimos cuadrados con pesos Hann. La energía explicada se evalúa en f y
f ± fs/(4N); se interpola el máximo de log E mediante una parábola. Bajo
100 Hz se repite con un cuarto del paso para reducir el error de interpolación.
El umbral limita el coste a ventanas de al menos 4096 muestras y claridad
[0.995, 0.9999); la claridad superior conserva el estimador original.
La escala fs/N corresponde a un bin de la ventana; se usa un cuarto de bin
para aproximar localmente el máximo.

## Resultados
El corpus sintético y las seis grabaciones reales pasan: 1326 pruebas sin
omisiones. En un benchmark AOT local, cinco rondas alternadas de 100 estimaciones
produjeron medianas de 299.89 a 588.92 µs (48 kHz, N=4096, 55 Hz),
648.16 a 1443.53 µs (96 kHz, N=8192, 55 Hz) y 323.51 a 476.63 µs
(48 kHz, N=4096, 440 Hz). La comparación usa la implementación anterior
al cambio y una señal sinusoidal con ruido determinista. El coste aumenta
en la ruta refinada; falta medir dispositivos móviles físicos.

Los umbrales de claridad delimitan señales con alta evidencia tonal y ruido
medible; 4096 es la menor ventana del corpus que habilita esta ruta.
El segundo ajuste se limita a f < 100 Hz porque allí hay pocos periodos
por ventana y la interpolación inicial presenta mayor sesgo. Son umbrales
empíricos del corpus, sujetos a revisión con grabaciones adicionales.

## Seguimiento de CI en macOS
Dos ejecuciones del benchmark DSP-05 midieron un aumento de 39 µs en FFT de Dart, aunque la fuente FFT no cambió. Se optimiza la mariposa con factor unidad, que evita multiplicaciones por cero y uno, y se conserva la comprobación numérica y la compuerta de rendimiento existente.
