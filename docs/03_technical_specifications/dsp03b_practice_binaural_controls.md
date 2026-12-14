# DOC-DSP-03B-2026-001: Preset y control de panorama binaural simple

- **Estado:** Review
- **Fecha de creación:** 2026-12-14
- **Última modificación:** 2026-12-14
- **Fase:** Fase 2
- **Issue:** [#913](https://github.com/Nicolas11Leon/Tunner/issues/913)
- **ADR:** [ADR-0320](../04_adrs/0320_dsp03b_practice_binaural_controls.md)

## 1. Resumen ejecutivo

DSP-03 ya integra en C11 un panner analítico ITD/ILD por pista, pero el preset de práctica existente solo modifica la matriz Dart. Esta especificación conecta el preset `Headphone Binaural Practice` con las pistas nativas de nota instrumental y toma de práctica, y expone un control de azimut para escuchas por auriculares.

La función se denomina “panorama binaural simple”. Emplea el modelo analítico existente; no usa HRIR medidas, SOFA ni una HRTF individualizada.

## 2. Contexto y fundamento

El panner nativo acepta un canal lógico, estado activo y azimut en grados; el comando ABI 34 ya suaviza el cambio durante el render. El preset actual tiene calibraciones para `instrument_note` y `practice_take`, pero no activa el procesador nativo. La matriz persistida no contiene aún estado binaural.

El dominio valida el ángulo en $[-180^\circ,180^\circ]$. La física de ITD/ILD no cambia en DSP-03B; las ecuaciones y constantes permanecen en [DOC-DSP-03](dsp03_native_binaural_panner.md).

## 3. Requerimientos funcionales

- **REQ-01:** `AudioDeviceMatrixEntity` serializa `binauralPannerEnabled` y `binauralPannerAzimuthDegrees`; si faltan en JSON, se interpretan como `false` y `0°`.
- **REQ-02:** El preset `headphone_binaural_practice` establece enable=true, azimut 0° y enruta `instrument_note`/`practice_take` a `master`; los demás presets usan enable=false.
- **REQ-03:** Al aplicar/restaurar/rollback de matriz, el motor sincroniza ambas pistas elegibles con el estado actual.
- **REQ-04:** Solo `instrument_note` y `practice_take` pueden ser habilitados por este preset. Las pistas DJ, master y otras no reciben el comando.
- **REQ-05:** El control UI muestra el valor en grados, limita el rango a −180°…+180°, guarda al terminar el arrastre y cambia el valor mediante una restauración atómica de matriz.
- **REQ-06:** Rollback restaura exactamente los valores anteriores; cambiar a otro preset retorna a bypass.
- **REQ-07:** La interfaz declara “panorama binaural simple” y no lo presenta como HRTF medida. El estado “habilitado” expresa configuración; no afirma que el fallback aplique espacialización.
- **REQ-08:** El dominio depende de un puerto por ID lógico de canal. Solo el adaptador FFI traduce el ID a índice de pista C11.
- **REQ-09:** La carga de preferencias al iniciar restaura enable y azimut junto con los demás campos persistidos.

### 3.1 Errores y bordes

JSON antiguo sin campos, valor no finito o fuera de rango, FFI no disponible, comando rechazado, cambio de preset durante reproducción, rollback después de editar azimut, canal lógico no elegible y render headless.

## 4. Diseño técnico

### 4.1 Dominio

El preset y la matriz contienen dos escalares, sin tipos Flutter/FFI. El mapper copia explícitamente ambos valores. Los presets no binaurales los dejan en bypass, y el valor JSON ausente conserva compatibilidad con sesiones anteriores.

### 4.2 Infraestructura

`IStudioAudioDeviceMatrixService.restoreMatrix` ya es el punto de persistencia/rollback de la matriz. Al reconstruir y sincronizar el estado DSP, una clase auxiliar configura `instrument_note` y `practice_take` mediante `INativeAudioEnginePort`. El port recibe el ID lógico; la implementación C11 traduce a su pista y usa el comando ABI 34 existente. No se añaden trabajo, memoria ni locks al callback.

### 4.3 Presentación

El panel de presets muestra una sección “Panorama binaural simple” con el azimut actual y un slider entero de −180° a +180°. El control queda inactivo con el preset en bypass. Editar crea una matriz nueva y llama `restoreMatrix`; la persistencia existente guarda el cambio.

## 5. Rendimiento y memoria

La configuración se envía fuera del callback, una vez por cambio de preset/azimut. El coste de procesamiento y el estado fijo por pista son los ya caracterizados en DSP-03; no se agrega buffer ni demora.

## 6. QA

- [ ] JSON roundtrip y defaults de matrices/presets antiguos.
- [ ] Mapeo: preset binaural activa dos pistas; presets no binaurales emiten bypass; ningún otro ID recibe el comando.
- [ ] Servicio verifica apply, persistencia, rollback y cambio de azimut.
- [ ] Widget verifica etiqueta, rango, estado disabled y reflejo inmediato del valor.
- [ ] Prueba de integración nativa renderiza `instrument_note` y `practice_take` con azimuts 0°/±90°, confirma salida bilateral y el retardo del modelo; verifica bypass transparente.
- [ ] `flutter analyze --no-pub`, pruebas focalizadas, gates arquitectónicos, LOC, CI y secret scan.

## 7. Referencias

- [DSP-03: panner analítico C11](dsp03_native_binaural_panner.md)
- [ADR-0314](../04_adrs/0314_native_rt_binaural_panner.md)
- [Issue #913](https://github.com/Nicolas11Leon/Tunner/issues/913)
