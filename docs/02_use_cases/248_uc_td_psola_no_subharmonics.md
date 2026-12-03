# Use Case 248: TD-PSOLA Pitch Shifting Without Subharmonic Artifacts

## Metadatos del Caso de Uso
- **ID del Caso de Uso:** `UC-DSP-248`
- **Título Oficial:** Desplazamiento Tonal TD-PSOLA sin Modulación Subarmónica
- **Fase Asociada:** Fase 2 (Vocal AutoTune & DSP Engine)
- **Estado:** `Approved`

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
graph TD
    User["Intérprete / Estudiante vocal"] -->|Ejecuta AutoTune / Shift| Processor["VocalAutoTuneProcessor"]
    Processor -->|Aplica ratio de afinación| Shifter["TdPsolaPitchShifter"]
    Shifter -->|Marcas glóticas fraccionales| Synth["Sintesis TD-PSOLA"]
    Synth -->|Salida limpia sin dry mix| Output["Buffer de Audio sin Subarmónicos"]
```

---

## 2. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor User as Usuario / Takes Engine
    participant Proc as VocalAutoTuneProcessor
    participant Shifter as TdPsolaPitchShifter
    participant Synth as Algoritmo TD-PSOLA Fraccional

    User->>Proc: processAudioBlock / processWavBytes
    Proc->>Shifter: shiftPitch(inputSamples, pitchShiftRatio, detectedPitchHz)
    Shifter->>Shifter: Validar shift activo (|ratio - 1.0| >= 0.005)
    Shifter->>Shifter: Calcular análisis glótico p0 y marcas fraccionales
    Shifter->>Synth: _synthesize...GrainsFractional()
    Note over Synth: Marcas fraccionales y sub-sample linear interpolation
    Synth-->>Shifter: Buffer sintetizado 100% wet (sin dry mix)
    Shifter-->>Proc: Buffer final limpio en [-1.0, 1.0]
    Proc-->>User: Audio procesado sin picos subarmónicos en 87-117 Hz
```

---

## 3. Precondiciones y Postcondiciones

- **Precondiciones:**
  - Buffer de audio PCM decodificado con frecuencia de muestreo $\ge 8\text{ kHz}$.
  - Frecuencia fundamental detectada $f_0$ en el rango soportado $27.5\text{--}4186.0\text{ Hz}$.
- **Postcondiciones:**
  - Buffer de audio desplazado tonalmente según el ratio de afinación.
  - Reanálisis MPM dentro de $\pm 10\text{ cents}$ del objetivo sin energía subarmónica espuria en la banda $87\text{--}117\text{ Hz}$.

---

## 4. Flujo Principal

1. El sistema recibe una solicitud de afinación o cambio tonal con un ratio específico.
2. El motor `TdPsolaPitchShifter` valida si el cambio tonal es activo.
3. Se calculan las marcas de análisis glótico y las marcas de síntesis fraccionales evitando la cuantización entera.
4. Los granos se sintetizan aplicando interpolación lineal sub-muestra.
5. Se elimina la mezcla con la señal seca (dry mix) cuando el cambio tonal es distinto de cero para prevenir el filtrado en peine (comb filtering) y latidos subarmónicos.
6. Se devuelve el buffer resultante libre de artefactos subarmónicos.

---

## 5. Flujos Alternativos y de Excepción

- **F_ALT_1 (Bypass Transparente):** Si el ratio de cambio tonal es prácticamente 1.0 ($|\text{ratio} - 1.0| < 0.005$), el sistema retorna la señal sin modificar con eficiencia óptima.
- **F_EXC_1 (Entrada Vacía o Silencio):** Si el buffer está vacío o el tono detectado es $\le 20\text{ Hz}$, se retorna copia directa del buffer sin procesar.
