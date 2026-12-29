# ADR-0366: Cada pista exportada lleva sus notas

- **Estado:** Propuesto
- **Fecha:** 2026-12-29
- **Decisor:** Nicolás León
- **Issue y expediente:** [#1559](https://github.com/Nicolas11Leon/Tunner/issues/1559) · [Expediente 1559](../08_expedientes/EST-E02/1559_cada_pista_con_sus_notas.md)
- **Casos de uso relacionados:** [UC-36](../02_use_cases/36_uc_audio_stem_export_and_midi_synthesis.md), [UC-156](../02_use_cases/156_uc_score_playback_coordinator_polyphonic_stems_and_stereo_export.md)
- **Relacionado:** corrige la exportación por pistas del [ADR-0148](0148_score_playback_coordinator_polyphonic_stems_and_stereo_export.md) y retira parte de la síntesis separada en el [ADR-0295](0295_stem_synthesizer_part_mixins.md)

---

## 1. Contexto

La exportación decide qué suena en cada pista por su posición en el mezclador: la primera lleva la partitura entera, la segunda un acorde mayor inventado y las demás otra vez la partitura.

Las notas de una canción pueden estar en tres sitios:

| Sitio | Quién lo llena | Cambia al editar |
|---|---|---|
| Partitura principal | Todas las canciones | Sí |
| Partitura propia de la pista (`stemScores`) | Importador MIDI y descomposición | No |
| Parte de un instrumento (`instrumentParts`) | Importador MIDI, ABC y conjuntos. En un instrumento transpositor guarda la nota escrita, no la que suena | No |

Una canción MIDI tiene sus notas en los tres. Si se exporta la copia propia, los cambios que el usuario hizo en la partitura se pierden sin aviso. Y no hay nada que diga qué pentagrama de la partitura principal corresponde a cada pista.

### Drivers

| Driver | Por qué pesa en la decisión |
|---|---|
| Quien exporta pistas las lleva a otro programa para mezclar | Una nota de más o de menos arruina la mezcla |
| La partitura principal es lo que el usuario ve y edita | Sus cambios tienen que oírse |
| Las canciones guardadas siguen en el disco de la gente | Lo nuevo no puede impedir abrirlas |

---

## 2. Decisión

1. **Una pista puede indicar dónde están sus notas en la partitura principal.** `AudioTrack` gana dos campos opcionales: `scoreStaff`, el pentagrama, y `scoreVoice`, la voz, que solo se usa cuando dos pistas comparten pentagrama. Se guardan con la pista. Los llenan el importador MIDI, el de ABC y las herramientas del MCP que crean pistas.
2. **Cada nota de la partitura principal va a una sola pista.** Se asigna a la primera que cumpla, en este orden:
   1. la pista de su pentagrama y su voz;
   2. la pista principal: la de la melodía de las canciones de fábrica y de la descomposición, o la primera sin pentagrama, parte ni partitura propia;
   3. la primera pista de su pentagrama;
   4. la primera pista con pentagrama.
3. **Las pistas que no reciben notas de la partitura principal usan las suyas:** primero la parte del instrumento, a la altura que suena, y después su partitura propia.
4. **Una pista sin notas no se exporta.** El resultado dice cuáles son, y lo muestran la app y el MCP.
5. **Una canción sin pistas se exporta como una sola pista** con toda la partitura. Hoy sale en silencio.
6. **Todas las pistas suenan con la misma síntesis,** la que ya usan las canciones completas. La percusión suena como percusión.

```mermaid
flowchart TD
    N["Nota de la partitura principal"] --> A{"¿Hay una pista con<br/>su pentagrama y su voz?"}
    A -- sí --> P1["Esa pista"]
    A -- no --> B{"¿Hay pista principal?"}
    B -- sí --> P2["La pista principal"]
    B -- no --> C{"¿Hay alguna pista<br/>con pentagrama?"}
    C -- sí --> P3["La primera del mismo<br/>pentagrama o, si no hay,<br/>la primera con pentagrama"]
    C -- no --> P4["Ninguna: cada pista<br/>tiene sus propias notas"]
```

---

## 3. Alternativas y trade-offs

### Cómo se sabe qué notas son de cada pista

| Alternativa | A favor | En contra | Resultado |
|---|---|---|---|
| **Guardar el pentagrama y la voz en la pista** | Los cambios de la partitura llegan a la exportación. Sirve para todos los importadores | Dos campos más en el modelo | Elegida |
| Usar siempre la partitura propia de la pista | No cambia el modelo | Exporta las notas de antes de editar | Descartada |
| Deducirlo del identificador y del orden de las pistas | No cambia el modelo | Falla en cuanto se quita o se añade una pista | Solo para las canciones MIDI ya guardadas |
| Que el editor cambie también las copias de cada pista | Una sola fuente por pista | Toca el editor, el historial y el guardado. Es otro trabajo | Descartada |

### Qué hacer con una pista sin notas

| Alternativa | A favor | En contra | Resultado |
|---|---|---|---|
| **No exportarla y decirlo** | El usuario sabe qué tiene | Un aviso más en la ventana | Elegida |
| Exportar un archivo en silencio | El número de archivos coincide con el de pistas | Parece un fallo de la app | Descartada |
| Crear un acompañamiento de verdad para ella | La canción suena completa | Es componer, no exportar. La descomposición ya lo ofrece | Descartada |

---

## 4. Consecuencias

**Mejora**

- Lo que se exporta es lo que está escrito, también después de editar.
- Las canciones sin pistas dejan de exportarse en silencio.
- Desaparecen tres formas de sintetizar una partitura. Queda una.

**Coste**

- Tres de las seis canciones de fábrica pasan de tres archivos de pista a uno, porque solo tienen escrita la melodía. Las otras tres son conjuntos y salen con un archivo por instrumento.
- En un conjunto, las partes de los instrumentos se crean una vez y no siguen los cambios de la partitura completa. Ya ocurre en la pantalla, y la exportación lo hereda: lo que se edite después no sale. Hasta ahora salía, aunque mezclado con notas inventadas. Lo resuelve el modelo único de canción ([EST-044](https://github.com/Nicolas11Leon/Tunner/issues/1589)).
- La melodía suena 2,1 dB más baja: la síntesis común usa la velocidad MIDI 100 y la que se retira equivalía a 127.
- Los archivos de exportaciones anteriores siguen en su carpeta. La app no los borra.
