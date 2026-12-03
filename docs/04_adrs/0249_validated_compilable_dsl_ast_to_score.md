# Architecture Decision Record (ADR) 0249: Validated and Compilable DSL AST to Score

## Estado
Aprobado

## Contexto
Tunner DSL requeria una evolucion para garantizar validacion semantica estricta (sin fallbacks silenciosos ante duraciones invalidas o alturas mal formadas), expansion gramatical (pistas, voces, compases, tonalidades, tresillos, velocidades y articulaciones), y compilacion robusta a `FullSongScore` para exportacion MusicXML y MIDI.

## Decision
1. Implementar `TunnerDslSemanticValidator` para verificar semantica de notas, duraciones y expresiones antes de la ejecucion o compilacion.
2. Utilizar estrictamente `PitchConverter` para el parseo de alturas musicales.
3. Extender el lexer, parser y AST para soportar `track`, `key`, `meter`, `voice`, `tuplet`, `vel`, ligaduras y articulaciones.
4. Implementar `TunnerDslCompiler` para transformar el AST en un `FullSongScore` compilable.

## Consecuencias
- Mayor robustez y seguridad contra scripts DSL malformados.
- Coherencia absoluta con el dominio teorico musical del proyecto mediante `PitchConverter` y `FullSongScore`.
- Trazabilidad y diagnósticos didácticos mejorados para el usuario.
