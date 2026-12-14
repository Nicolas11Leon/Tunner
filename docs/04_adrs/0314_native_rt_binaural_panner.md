# ADR-0314: Panner binaural analítico en render C11

## Estado

Aceptado para DSP-03 (#649); validación pendiente mediante CI y revisión de audio.

## Contexto

El repositorio ya contiene un procesador analítico ITD/ILD en Dart, probado como código de dominio, y una ruta de audio nativa C11 consumida por FFI. El panner Dart no participa en el callback de `NativeAudioEngineFfi`, por lo que activar el preset de práctica no aplica sus retardos al audio de esa ruta. El nombre histórico HRTF exagera el modelo: no usa HRIR medidas ni archivos SOFA.

La espacialización debe residir en proceso, con memoria determinista y sin I/O, asignaciones, locks ni espera en el callback.

## Decisión

Añadir el panner analítico ITD/ILD como estado fijo por pista en el motor C11 y controlarlo con la cola de comandos lock-free existente. El wrapper Dart solo construirá/enviará comandos; el dominio Dart conserva las fórmulas para el modelo y pruebas de referencia. La entrada del efecto será monoaural y su salida binaural L/R. La frecuencia de corte de la sombra ILD se reduce linealmente de 18 kHz a 1.5 kHz según el ángulo lateral efectivo, alcanzando máxima atenuación en ±90° y corte alto simétrico al frente y atrás; el test FFI de 12 kHz exige una reducción de al menos 75% respecto del canal ipsilateral.

El ITD seguirá el modelo esférico de Woodworth usando $r=0.0875$ m y $c=343$ m/s. La ILD será una sombra espectral contralateral aproximada con filtro IIR de primer orden y corte dependiente del ángulo lateral efectivo $\theta_e=\min(|\theta|,\pi-|\theta|)$: $f_c=18000-(18000-1500)2\theta_e/\pi$ Hz. El corte cae hasta 1500 Hz a ±90° y vuelve a 18000 Hz hacia el frente y atrás; el test FFI de 12 kHz exige al menos 75% de reducción en el oído contralateral. El retardo y parámetros audibles se suavizarán durante 5 ms. El estado del panner estará deshabilitado por defecto y la rampa se configurará fuera del callback, sin asignaciones durante render. El comando `TUNNER_CMD_SET_TRACK_BINAURAL_PANNER` usa el ID ABI 34; el ID 32 queda reservado al de-zippering y el 33 a la selección de fuente.

La UI conservará el nombre “panorama binaural simple”. No se implementará HRIR/HRTF medida ni individualización en esta decisión.

## Consecuencias

### Positivas

- La configuración de azimut puede afectar audio real del motor nativo.
- El callback usa buffers fijos por pista y el contrato FFI existente.
- La semántica del producto evita prometer HRTF individualizada.

### Costos y límites

- Duplica las ecuaciones del modelo en C y Dart; pruebas cruzadas deben prevenir divergencia.
- La cabeza esférica aproximada no resuelve cues espectrales de pabellón, elevación ni variación entre oyentes.
- Cada panner añade 512 bytes de buffers por pista para 64 muestras por oído, además de estado escalar.

## Referencias

- [DOC-DSP-03](../03_technical_specifications/dsp03_native_binaural_panner.md)
- [UC-111](../02_use_cases/111_uc_binaural_hrtf_3d_spatial_panner.md)
- [Plan DSP-03](../05_implementation_plans/plan_binaural_hrtf_3d_spatial_panner.md)
