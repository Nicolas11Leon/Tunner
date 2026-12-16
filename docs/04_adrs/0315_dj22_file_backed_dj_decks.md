# ADR-0315: Reproducción file-backed para los Decks DJ

## Estado

Aceptado para implementación en DJ-22.

## Contexto

La ruta DJ actual lee paths completos a bytes, convierte WAV a arreglos PCM y copia los canales al grafo nativo. DSP-13A/13B ya ofrecen un productor de archivo con decoder fuera del callback, memoria PCM acotada y controles generation-safe. El análisis BPM existente usa un buffer PCM completo y una autocorrelación de onsets.

## Decisión

Los paths locales de los decks se conectan al stream nativo existente. El análisis temporal se ejecuta en un Isolate mediante el analizador C11, que decodifica por bloques y acumula una correlación equivalente al estimador de referencia. Conserva solo la ventana necesaria de onsets y una suma por lag (60–180 BPM), no la forma de onda completa. Un contador de generación descarta resultados obsoletos. Las fuentes sin path local mantienen el fallback de bytes.

No se añade I/O ni decodificación al callback, ni se reemplaza la referencia de BPM antes de demostrar paridad en fixtures.

## Consecuencias

- El consumo de memoria de playback y análisis queda acotado por buffers fijos.
- El decoder de análisis duplica I/O/decode mientras se reproduce; corre en un Isolate separado de UI y sus resultados se descartan al reemplazar el deck.
- La equivalencia numérica exige procesar los mismos bloques RMS, onset, rango de lag, prior e interpolación que el estimador actual.
- Si la API del plugin no ofrece un path legible, el fallback conserva comportamiento actual y documenta su capacidad.
