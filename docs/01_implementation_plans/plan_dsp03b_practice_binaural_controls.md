# Plan de Implementación: DSP-03B — Controles binaurales de práctica

- **ID del Plan:** PLAN-F2-DSP03B-2026-001
- **Título:** Activar el panner C11 desde el preset de práctica y controlar su azimut
- **Fase:** Fase 2
- **Estado:** Propuesto
- **ADR:** [ADR-0320](../04_adrs/0320_dsp03b_practice_binaural_controls.md)
- **Especificación:** [DSP-03B](../03_technical_specifications/dsp03b_practice_binaural_controls.md)
- **Issue:** [#913](https://github.com/Nicolas11Leon/Tunner/issues/913)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Hacer que el preset `headphone_binaural_practice` enrute a `master` y active el panner analítico C11 en `instrument_note` y `practice_take`, y permitir ajustar su azimut compartido entre −180° y +180°. El estado persistido debe apagarse al aplicar otro preset y restaurarse al cargar preferencias o ejecutar rollback.

### 1.2 Límites

- **Incluido:** estado persistido de enable/azimut, mapeo del preset, sincronización por el puerto nativo, control visible del azimut, pruebas de servicio/widget/FFI e integración nativa.
- **Excluido:** HRTF/HRIR medidas, SOFA, personalización anatómica, cambios al modelo acústico de DSP-03 y activación en pistas DJ/Studio.

## 2. Dependencias y tecnología

- Reutilizar el comando ABI 34 y el procesador por pista ya integrado por DSP-03.
- Mantener el motor de audio C11 y el fallback actual; sin paquetes ni dependencias nuevas.
- El dominio expone el control por ID lógico de canal. La capa FFI resuelve esos IDs a pistas C11, sin que `lib/core` importe módulos de `lib/features`.
- El preset y la matriz guardan `enabled` y azimut; campos ausentes en documentos antiguos equivalen a `false` y `0°`.

## 3. Ejecución

### Paso 1: Contratos y documentación
- [ ] Definir campos, defaults, persistencia, rollback y canales elegibles.
- [ ] Completar UC-295, especificación y ADR-0320.

### Paso 2: Infraestructura y dominio
- [ ] Añadir estado compatible hacia atrás al preset y a la matriz.
- [ ] Sincronizar los dos canales permitidos mediante el puerto de audio nativo.
- [ ] Mantener bypass para presets distintos y cuando el campo no exista.

### Paso 3: Presentación
- [ ] Mostrar “Panorama binaural simple” y un slider de −180° a +180° solo activo con el preset.
- [ ] Enviar el cambio por `restoreMatrix`, conservando rollback y persistencia.

### Paso 4: Verificación
- [ ] Pruebas de mapeo, JSON antiguo/nuevo, aplicación/rollback, widget, comando FFI y render nativo.
- [ ] `flutter analyze --no-pub`, pruebas focalizadas, gates ARCH-2/ARCH-07, LOC ≤700, CI y secret scan verdes.

## 4. Rollback

Aplicar un preset distinto o restaurar la matriz anterior deja ambas pistas en bypass. Si el control altera rutas no destinadas a práctica, revertir el PR completo; el comando C11 existente permanece disponible y desactivado por defecto.

## 5. Criterios de aceptación

- [ ] El preset de auriculares activa ambas pistas de práctica con azimut inicial 0°.
- [ ] Cualquier otro preset y la matriz antigua mantienen el panner desactivado.
- [ ] El slider muestra el valor mientras se arrastra y persiste al soltarlo; actualizarlo llega al motor C11.
- [ ] Rollback restaura el estado previo de bypass/azimut y la ruta estéreo del canal.
- [ ] La etiqueta no afirma HRTF real.
- [ ] Analyzer, suites pertinentes, checks arquitectónicos, LOC, CI y secret scan pasan.
