# UC-220: Mantener la síntesis de stems al reorganizar sus módulos

## Actor y objetivo

**Actor principal:** función de exportación de stems. **Objetivo:** sintetizar y exportar muestras con el motor conocido aunque sus responsabilidades se distribuyan en módulos pequeños.

## Diagrama de casos de uso

```mermaid
flowchart LR
  Export["Exportar partitura / stems"] --> Facade(("StemAudioSynthesizer"))
  Facade --> Timing(("Resolver tempo y duración"))
  Facade --> Render(("Sintetizar fallback o SoundFont"))
  Facade --> Encode(("Codificar WAV / MIDI"))
  Render --> PCM(("Conservar PCM de referencia"))
```

## Diagrama de secuencia

```mermaid
sequenceDiagram
  actor C as Consumidor
  participant F as Fachada StemAudioSynthesizer
  participant S as Mixin de síntesis
  participant E as Mixin de exportación
  participant W as Codec WAV/MIDI
  C->>F: Solicita síntesis/exportación
  F->>S: Calcula muestras con perfil existente
  S-->>F: PCM Float64
  F->>E: Ensambla stems/mixdown
  E->>W: Codifica los buffers en formatos existentes
  W-->>C: Archivos de salida
  C->>C: Compara length, muestras de referencia y pico
```

## Precondiciones

- La partitura y configuración de render son válidas conforme a sus contratos existentes.
- Los perfiles fallback tienen baseline de referencia para la versión anterior.

## Flujo principal

1. El consumidor usa la fachada `StemAudioSynthesizer`.
2. La operación delega a la responsabilidad del mixin correspondiente.
3. Los motores reproducen la misma secuencia de cálculos y llamadas que antes.
4. La exportación empaqueta los mismos samples con los codecs existentes.
5. Las pruebas comparan salida de referencia antes y después.

## Flujos alternativos y de error

- Partitura vacía entrega el buffer vacío/silencio según el método actual.
- Si existe SoundFont/pool, se conserva la delegación actual y se omite el fallback.
- Una toma corrupta o ausente sigue el mismo camino de descarte o PCM crudo existente.
- Cualquier discrepancia de muestras cancela la integración hasta encontrar la reordenación numérica.

## Postcondiciones

- API, formato y PCM observables se conservan.
- Cada módulo fuente tiene menos de 700 LOC y responsabilidad acotada.
