# DOC-QA-09: Fuzzing determinista de parsers musicales

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-09-2026-001`
- **Título Oficial:** Fuzzing determinista y acotado de parsers musicales
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 4
- **Autor / Revisor Principal:** Tunner Core Team

## 1. Resumen Ejecutivo

Este documento especifica una suite de fuzzing local para los parsers MusicXML, MIDI Standard File, ABC y Tunner DSL. La suite crea entradas válidas mínimas, las trunca o muta de forma determinista y ejecuta las APIs reales de importación/parser para detectar excepciones inesperadas y resultados inconsistentes.

El conjunto corre offline dentro de `flutter_test`, no añade paquetes ni toca código en la ruta de audio. Los límites de tamaño e iteraciones hacen que cada CI repita el mismo corpus en tiempo acotado; no sustituye fuzzing prolongado ni auditoría de terceros.

## 2. Contexto del Problema y Justificación Técnica

### 2.1 Planteamiento del Problema

Las pruebas unitarias actuales cubren casos válidos y algunos errores elegidos, pero no recorren sistemáticamente combinaciones de bytes truncados, longitudes corruptas, tokens incompletos y delimitadores rotos. Los archivos externos llegan sin confianza y una excepción no controlada puede interrumpir importación o edición.

### 2.2 Fundamento Técnico

La secuencia pseudoaleatoria de 32 bits usa xorshift con estado no nulo:

$$x \leftarrow x \oplus (x \ll 13),\quad x \leftarrow x \oplus (x \gg 17),\quad x \leftarrow x \oplus (x \ll 5)$$

Después de cada operación se conserva el patrón de 32 bits. La misma semilla inicial y orden de mutaciones producen las mismas entradas; no se usa `Random()` del runtime. Los truncamientos se toman en posiciones de cabecera, mitad y final para que el corpus incluya límites estructurales además de bytes aleatorios.

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** La suite ejecuta los cuatro formatos: MusicXML, MIDI, ABC y Tunner DSL.
- **REQ-02:** Cada formato comienza con una semilla mínima válida para separar errores del mutador de formatos no soportados.
- **REQ-03:** Truncamientos, flips de bits, sustituciones, inserciones y borrados se derivan de semilla fija y quedan repetibles.
- **REQ-04:** Cada parser procesa una semilla válida, prefijos truncados en posiciones 0, 1, 4, mitad y último byte, más 96 mutaciones deterministas (24 de cada clase); entradas binarias y de texto limitadas a 16 KiB.
- **REQ-05:** Un parser puede devolver un resultado válido o rechazar entrada malformada mediante el error de formato permitido por su API. RangeError, StateError, errores de tipo, aserciones u otra excepción no documentada fallan la prueba.
- **REQ-06:** Los resultados exitosos respetan invariantes estructurales básicas: colecciones no nulas, contadores no negativos y medidas/notas acotadas por el tamaño de la entrada y límites propios del parser.
- **REQ-07:** Sin servicios, red, nuevos paquetes, sleeps, archivos temporales ni cambios de producción salvo que un caso reducido revele un defecto.

### 3.2 Casos de Borde y Condiciones de Error

- Entrada vacía, un byte, prefijo parcial, cabecera completa sin payload y EOF dentro de longitud declarada.
- Longitudes MIDI/XML incorrectas, eventos MIDI incompletos, declaraciones ABC incompletas, escapes/cuerdas cortados y delimitadores DSL sin cierre.
- Bytes UTF-8 inválidos para entradas de texto; los parsers conservan su política existente de decodificación/rechazo.
- Mutación que produzca un archivo válido distinto: se acepta solo si el resultado cumple invariantes.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

No se modifican entidades musicales ni se añade lógica de fuzzing a `lib/`. El test consume `ParsedScoreResult` y `TunnerDslParseResult` y verifica invariantes sin depender de Flutter UI.

### 4.2 Capa de Infraestructura / Datos

La prueba llama directamente a `MusicXmlScoreParser`, `MidiScoreParser`, `AbcScoreParser` y `TunnerDslParser`. Los mutadores viven en `test/`; sus buffers tienen tamaño máximo explícito y no se retienen entre casos. Cada parser corre secuencialmente para que el consumo máximo sea la entrada individual, no cuatro corpus en paralelo.

### 4.3 Capa de Presentación

No aplica: no hay cambio de UI ni de ViewModels.

## 5. Criterios de Rendimiento y Benchmarking

- Cada entrada tiene un máximo de 16 KiB.
- La cantidad total se mantiene fija por formato; ninguna iteración usa red, I/O o espera activa.
- El tiempo total se registra en el resultado de CI/local y debe permanecer inferior a 10 s en runner estándar; si excede, reducir el número de mutaciones conservando todas sus clases.
- La semilla impresa en el nombre del test permite reproducir un fallo sin persistir archivos binarios.

## 6. Plan de Pruebas y Validación (QA)

- Prueba de repetibilidad: dos generadores con igual semilla producen exactamente las mismas mutaciones.
- Prueba por formato con corpus semilla, truncamientos y mutaciones.
- Invariantes de salida y tipos de error explícitos.
- Ejecución de los tests unitarios existentes de los cuatro parsers y `flutter analyze --no-pub`.
- CI completa, límites de LOC e import graph/Tarjan según la matriz del repositorio.

### Resultado local inicial

La nueva suite QA-09 y las pruebas existentes de MusicXML, MIDI, ABC y Tunner DSL pasan juntas (25 tests). `flutter analyze --no-pub` reporta cero hallazgos. Los gates locales de import graph/Tarjan, cero SCC, Clean Architecture y DOC hygiene pasan (25 tests adicionales). La ejecución del CI remoto queda pendiente en el PR.

## 7. Referencias Técnicas

1. [Standard MIDI Files Specification, MIDI Association](https://midi.org/standard-midi-files-specification).
2. [MusicXML 4.0 specification, W3C](https://www.w3.org/2021/06/musicxml40/).
3. [Dart Language Tour: Exceptions](https://dart.dev/language/error-handling).
