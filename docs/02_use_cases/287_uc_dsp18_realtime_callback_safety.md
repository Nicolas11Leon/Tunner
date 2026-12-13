# UC-287: Auditar seguridad de tiempo real del callback de audio

## Diagrama de casos de uso

```mermaid
flowchart LR
  CI[CI Linux] --> Audit((Verificar callback C11))
  Audit --> Render[Invocar callback de miniaudio]
  Audit --> Probe[Contar asignaciones y locks]
  Probe --> Result[Resultado cero llamadas prohibidas]
```

## Diagrama de secuencia

```mermaid
sequenceDiagram
  participant CI
  participant Probe as realtime_probe
  participant Engine as TunnerAudioEngine
  participant SF2 as TunnerSf2Synth
  CI->>Probe: ejecutar check_realtime.sh
  Probe->>Engine: crear motor y buffers
  Probe->>SF2: cargar SoundFont y encolar note-on
  Probe->>Engine: adjuntar SF2 a track pull
  Probe->>Probe: activar wrappers
  Probe->>Engine: callback miniaudio (tono, captura, pull, clip PCM)
  Probe->>Engine: _tunner_ma_duplex_callback(device, out, in, 128) con SF2
  Engine->>SF2: render pull y drenar eventos
  Probe->>Probe: desactivar wrappers y comprobar contador == 0
  Probe-->>CI: exit code 0 o fallo explícito
```

## Precondiciones

- Compilador C11, pthread y GNU ld con `--wrap` disponibles.
- SoundFont versionado accesible desde el repositorio.
- El motor, sintetizador y buffers se crean antes de medir.

## Postcondiciones

- Se procesan bloques de audio sin asignaciones/liberaciones ni mutex dentro del callback medido.
- El fixture libera las instancias fuera de la región medida.

## Flujo principal

1. Crear un motor con buffers preasignados.
2. Preparar tono, captura, callback pull, clip PCM y SF2 con nota encolada.
3. Llamar al callback real con entrada/salida sintética para cada ruta.
4. Verificar que el contador de llamadas prohibidas siga en cero.
5. Informar éxito al job de CI.

## Flujos alternativos y de error

- Si falla la carga del SF2 o el acople al motor, terminar con error.
- Si cualquier wrapper observa alloc/free/lock, imprimir el conteo y fallar.
- Si el build no incluye miniaudio, no compilar silenciosamente el caso; reportar que la configuración de prueba no satisface el contrato.
