# ADR 0338: compuerta adaptativa en el worker

- Estado: Aceptado
- Contexto: un umbral fijo produce detecciones espurias cuando cambia el ruido.
- Decisión: estimar RMS de fondo en ventanas sin tono, con adaptación temporal,
  límite de transitorios e histéresis. La calibración define el umbral mínimo.
- Consecuencias: el ruido no tonal puede elevar el umbral; los tonos ambientales
  sostenidos siguen siendo ambiguos. El estado se reinicia al reconfigurar.
