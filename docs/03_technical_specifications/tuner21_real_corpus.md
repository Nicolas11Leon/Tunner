# DOC-TUNER-2026-21: Corpus de grabaciones instrumentales

## Metadatos
- Estado: Review
- Fecha: 2026-12-15
- Fase: Fase 1
- Autor: Mantenedor

## 1. Resumen
El corpus incorpora grabaciones acústicas con referencia independiente para evaluar el detector de tono.

## 2. Fundamento
La desviación se expresa como 1200 log2(f_medida/f_referencia). Las notas reales no coinciden necesariamente con 12-EDO; la referencia se estima sobre cada fragmento mediante una búsqueda espectral con ventana Hann.

## 3. Requisitos
- REQ-01: conservar procedencia, licencia y hashes de cada muestra.
- REQ-02: comparar la estimación con la referencia medida y tolerancias documentadas.
- REQ-03: ejecutar pruebas sin red ni omisiones.

## 4. Diseño
Fuente: Versilian Community Sample Library, CC0 1.0. Se conservan fragmentos mono PCM de 16 bits de instrumentos acústicos. La preparación y referencias se documentan junto a los archivos.

## 5. Rendimiento
Las muestras son breves y se leen solo en pruebas.

## 6. Validación
Pruebas del corpus real y sintético, análisis y CI.

## 7. Referencias
https://github.com/sgossner/VCSL/tree/c1ea7bcc3c7309650ab0da9d15c9cd1fbc4a4c7e

## 8. Refinamiento de señales ruidosas
Para alta claridad y ventanas largas, el refinamiento usa una regresión
senoidal ponderada por Hann con término DC. El paso fs/(4N) y la segunda
iteración en graves se justifican en el spike TUNER-21. Los módulos NSDF y
espectral son partes de la misma biblioteca Dart y conservan la API pública.
