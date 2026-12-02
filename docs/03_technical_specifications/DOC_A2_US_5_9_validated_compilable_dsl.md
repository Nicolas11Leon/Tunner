# Especificacion Tecnica: DSL Validado, Ampliado y Compilable a Partitura (US 5.9)

## 1. Vision General
Este documento detalla la arquitectura tecnica para la validacion semantica estricta, la expansion gramatical y la compilacion directa desde el AST de Tunner DSL hacia `FullSongScore` y `HierarchicalScore`.

## 2. Componentes de Arquitectura
- **`TunnerDslSemanticValidator`**: Analiza el AST generado por `TunnerDslParser` en busqueda de anomalias semanticas (duraciones negativas, denominador cero en fracciones como `1/0`, alturas invalidas). Emite diagnósticos estructurados con linea, columna y mensaje explicativo.
- **`PitchConverter` Integration**: Utiliza el codec canonico `PitchConverter.parse()` para validar y transformar representaciones de notas a `SpelledPitch`, prohibiendo fallbacks silenciosos.
- **Gramatica Ampliada**: Soporta nuevas construcciones lexicas y sintacticas:
  - `track <nombre> { ... }`
  - `key <clave>;` (ej. `C maj`, `A min`)
  - `meter <num>/<den>;` (ej. `4/4`, `3/4`)
  - `voice <id> { ... }`
  - `tuplet <num>/<den> { ... }`
  - `vel <valor>;` (dinamica MIDI 0-127)
  - Ligaduras (`~`) y articulaciones (`staccato`, `accent`, `tenuto`).
- **`TunnerDslCompiler`**: Transforma el AST validado en una instancia de `FullSongScore` integrada con los flujos de exportacion a MusicXML y MIDI del proyecto.

## 3. Garantias de Rendimiento y Calidad
- Ejecucion determinista en memoria sin dependencias de red u hilos bloqueantes.
- Cobertura de pruebas unitarias y de integracion rigurosa en `test/features/dsl/a2_us_5_9_dsl_compiler_test.dart`.
