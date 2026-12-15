# Corpus VCSL

Grabaciones de Versilian Community Sample Library, publicadas bajo CC0 1.0.
La revisión, ruta original y SHA-256 de cada archivo están en manifest.json.
Fuente: https://github.com/sgossner/VCSL/tree/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e

Los fragmentos comienzan a 100 ms y contienen 8192 muestras a la frecuencia
original. Los canales se promedian y se cuantizan a PCM de 16 bits. La
referencia se obtiene del máximo espectral con ventana Hann, FFT de 524288
puntos e interpolación parabólica logarítmica. Los nombres originales usan
una convención de octava distinta de la notación MIDI científica.

Para reproducir: descargar las rutas sourcePath de la revisión indicada,
guardar cada WAV original por su nombre de archivo en un directorio y ejecutar:

    OPENBLAS_NUM_THREADS=1 python3 prepare.py /ruta/a/originales

Se requieren NumPy y SciPy. El manifiesto existente aporta las rutas y hashes
originales; la preparación verifica los hashes antes de generar los fragmentos.
