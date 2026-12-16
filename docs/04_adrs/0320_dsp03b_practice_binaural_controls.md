# ADR-0320: Conectar el preset de práctica al panner analítico C11

- **Estado:** Propuesto
- **Fecha:** 2026-12-14

## Contexto

DSP-03 ya ofrece un comando nativo por pista (ABI 34), pero `AudioProfilePresetEntity` y `AudioDeviceMatrixEntity` no guardan su estado. El preset de auriculares identifica `instrument_note` y `practice_take`; un comando emitido para el master, DJ u otra pista sería un cambio de producto incorrecto. El dominio core no debe importar el adaptador FFI.

## Decisión

Guardar `enabled` y azimut en el preset y la matriz, con defaults compatibles `false`/`0°`. El preset binaural enruta a master y habilita solo `instrument_note` y `practice_take`; los demás presets apagan el efecto. La restauración de preferencias conserva esos campos. El servicio envía control a través de un puerto que recibe el ID lógico. El adaptador nativo valida los dos IDs y los traduce a índices C11. La UI modifica la matriz por su camino existente de persistencia y rollback, y marca el control como habilitado sin afirmar que el fallback espacializa.

## Consecuencias

### Positivas

- El preset cambia audio real de las pistas para las que fue diseñado.
- Restauración, persistencia y rollback conservan el mismo estado.
- Core permanece desacoplado de FFI y el callback no recibe trabajo nuevo.

### Costos y límites

- El adaptador mantiene una lista explícita de canales que admiten esta función.
- El panner solo tiene efecto con el motor nativo; el fallback no promete espacialización.
- La aproximación es panorámica binaural analítica, no HRTF medida.

## Alternativas consideradas

- Configurar solo el motor Dart: no afecta la ruta C11 real.
- Enviar índices C11 desde el dominio: acopla la matriz al layout interno del motor.
- Activar el panner en todas las pistas del preset: también alteraría fuentes que el preset no identifica como práctica.

## Referencias

- [DOC-DSP-03B](../03_technical_specifications/dsp03b_practice_binaural_controls.md)
- [ADR-0314](0314_native_rt_binaural_panner.md)
- [Issue #913](https://github.com/Nicolas11Leon/Tunner/issues/913)
