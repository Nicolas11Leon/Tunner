# ADR 0231: Modelo de Cancion Completa, Partes, Notas Expresivas, Forma y Percusion General MIDI

## Estado
Aprobado

## Contexto
El sistema Tunner requiere un modelo de dominio puro en Dart (sin dependencias de UI ni Flutter) capaz de representar una partitura u obra musical completa con multiples partes instrumentales/vocales, notas con atributos expresivos completos (ligaduras, dinamicas, articulaciones, notas de gracia, letras), compases validados por voz contra la signatura de tiempo, estructura formal de la cancion (secciones, repeticiones, voltas, D.C., D.S., Coda), pista de acordes armonicos, metadatos y mapeo de percusion General MIDI.

## Decision
1. Se implementaran entidades inmutables y de valor (Value Objects) puras en `lib/core/domain/theory/` que extiendan la infraestructura existente (`SpelledPitch`, `Interval`, `MusicalDuration`, `TimeSignature`, `ChordSymbol`, etc.).
2. `Part`: Representa una parte instrumental o vocal con ID, instrumento, programa GM, banco, canal, lista de pentagramas (`staves`), transposicion por `Interval` y rango vocal/instrumental.
3. `ExpressiveNote`: Representa una nota musical expresiva con altura opcional (`SpelledPitch?` para silencios o notas percusivas), duracion (`MusicalDuration`), voz (`int`), ligadura (`NoteTie`), velocidad MIDI, dinamica, articulaciones, ligadura de expresion (`slur`), letra (`lyric`) y gracia (`grace`).
4. `TheoryMeasure`: Representa un compas que valida estrictamente la suma de duraciones por cada voz contra la signatura de tiempo (`TimeSignature`) del compas.
5. `Section` y `SongForm`: Modela la estructura formal con repeticiones, voltas, D.C., D.S., Coda y secciones nombradas.
6. `ChordTrack`: Pista cronologica o por compas de cifrados de acordes (`ChordSymbol`).
7. `SongMetadata`: Metadatos de la obra (titulo, compositor, letrista, derechos, tempo inicial, armadura, etc.).
8. `GmPercussionMap`: Diccionario y validacion de notas MIDI de percusion estandar General MIDI (rangos 35 a 81).
9. `FullSongScore`: Agregado raiz que consolida metadatos, partes, compases, forma, pista de acordes y conversion bidireccional `toJson`/`fromJson`.

## Consecuencias
- Cobertura completa de la especificacion A2-US-3.5 para composicion, edicion y reproduccion offline.
- Cero acoplamiento con Flutter o frameworks graficos, permitiendo ejecucion en CLI, pruebas unitarias veloces y motores de audio nativos.
