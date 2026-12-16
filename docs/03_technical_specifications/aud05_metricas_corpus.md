# DOC-QA-2026-AUD05 · Métricas del corpus de transcripción

En revisión · Global · 2026-12-10 · Codex

## Propósito y fundamento

El evaluador usa la secuencia cronológica de ataques anotados y la de segmentos con tono. Para cada ataque de referencia toma la primera detección disponible dentro de los 65 ms que ya admite UC-252. Cada detección participa a lo sumo una vez.

## Especificación

Una pareja cuenta como acierto temporal. Su altura es correcta cuando ambas frecuencias son positivas y el valor absoluto de 1200 log₂(f detectada / f esperada) es como máximo 50 cents, medio semitono. Una referencia sin pareja sigue en el denominador de precisión tonal. Una detección sobrante reduce la precisión temporal.

## Diseño y coste

El cálculo pertenece al evaluador de QA. Para R referencias y D detecciones mantiene el límite previo O(RD) y un vector de D marcas. No interviene en el procesamiento de audio del producto.

## Validación

Los controles de inserción y omisión ejercitan un error en la mitad de la frase. UC-252 conserva F1 mínimo de 0,90 y precisión tonal mínima de 0,95. Referencia: test/features/transcription/a2_us_7_6_acoustic_validation_corpus_test.dart.
