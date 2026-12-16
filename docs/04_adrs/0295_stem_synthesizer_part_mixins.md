# ADR-0295: Separar StemAudioSynthesizer en mixins de biblioteca

## Estado

Aceptado para implementación QA-22.

## Contexto

`StemAudioSynthesizer` contiene más de 1.100 líneas y reúne síntesis, codificación, entrada de tomas y exportación. El límite del repo impide editarlo mientras siga monolítico. Se deben preservar el API público, el constructor const y la privacidad de helpers compartidos en el refactor.

## Decisión

Conservar el archivo principal como biblioteca/fachada y extraer las operaciones a mixins definidos en archivos `part` de la misma biblioteca. La clase compuesta aplica los mixins, conserva `defaultSampleRate`, `ticksPerBeat` y `midiPitchToFrequency`, y no almacena estado nuevo. Los parámetros fallback viven en un catálogo sin modificar la operación de síntesis.

## Consecuencias

- Cada módulo se puede mantener y auditar por debajo del límite de 700 LOC.
- Los mixins comparten tipos privados sin exponer helpers de codec como API pública.
- No se agrega costo de despacho/estado por muestra; los cuerpos de método permanecen sin cambio algorítmico.
- Nuevos mixins deben declarar explícitamente las dependencias de métodos que usan para que el analizador detecte composición incompleta.
- Las regresiones PCM deben ejecutarse antes de integrar la reorganización.
