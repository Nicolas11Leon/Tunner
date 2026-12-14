# Caso de Uso 111: Panorama binaural analítico ITD/ILD

## Metadatos

- **ID del Documento:** `DOC-USECASE-2026-111`
- **Título Oficial:** Aplicar panorama binaural analítico a una pista mono para auriculares
- **Estado:** Review
- **Fecha de Creación:** 2026-11-18
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 2
- **Actor Principal:** Músico o estudiante de práctica auditiva
- **Actores Secundarios:** `NativeAudioEngineFfi`, cola de comandos C11 y procesador de pista

## Resumen

El caso permite posicionar una fuente monofónica en el plano horizontal para escucharla en auriculares estéreo. Usa el ITD analítico de Woodworth y una aproximación ILD de primer orden. No es una HRTF medida ni proporciona elevación perceptual o individualización anatómica; el producto la etiqueta “panorama binaural simple”.

## Precondiciones y Postcondiciones

### Precondiciones

- El motor C11 está inicializado a 44.1 o 48 kHz.
- La pista objetivo contiene una fuente mono y el índice está dentro de rango.
- El estado fijo del panner se inicializó fuera del callback y está deshabilitado por defecto.

### Postcondiciones

- Con el panner habilitado, la salida L/R incorpora ITD/ILD según el azimut configurado.
- El retardo físico calculado es como máximo 0.656 ms con $r=0.0875$ m y $c=343$ m/s.
- Con bypass, la pista conserva la salida estéreo que habría generado la cadena previa.
- El render no realiza I/O, asignaciones, locks ni espera.

## Diagrama Formal de Caso de Uso

```mermaid
flowchart LR
    Actor((Músico / estudiante))
    subgraph Tunner[Motor local Tunner]
      API[NativeAudioEngineFfi]
      Queue[Cola SPSC de comandos]
      Track[Estado fijo del panner por pista]
      DSP[ITD Woodworth + filtro ILD]
      Output[Salida estéreo L/R]
    end
    Actor --> API
    API --> Queue
    Queue --> Track
    Track --> DSP
    DSP --> Output
```

## Flujo Principal

1. La aplicación envía por FFI la habilitación y el azimut para una pista.
2. La cola SPSC transporta el comando al hilo de audio.
3. El callback consume el comando y actualiza el objetivo de parámetros con rampa fija.
4. Por muestra, el procesador lee los buffers circulares, aplica el retardo fraccionario contralateral y el filtro ILD.
5. El motor mezcla la salida binaural procesada a su bus y actualiza medidores.

## Flujos Alternativos y de Error

- **Índice fuera de rango:** el wrapper devuelve error y el motor no cambia estado.
- **Azimut no finito:** se rechaza el comando y se mantiene el último objetivo válido.
- **Comando deshabilitado:** el procesador no cambia las muestras L/R.
- **Cola llena:** el wrapper reporta el fallo; el audio sigue usando el último estado aplicado.
- **Fuente estéreo:** el llamador conserva bypass; el contrato de esta versión no convierte fuentes estéreo a mono automáticamente.

## Diagrama de Secuencia

```mermaid
sequenceDiagram
    autonumber
    actor User as Músico / aplicación
    participant FFI as NativeAudioEngineFfi
    participant Q as Cola SPSC
    participant C as Callback C11
    participant P as Panner por pista
    participant B as Bus estéreo
    User->>FFI: setTrackBinaural(track, enabled, azimuth)
    FFI->>Q: enqueue POD command
    loop Por bloque de audio
      C->>Q: consumir comandos
      Q-->>C: enable y azimut
      C->>P: rampar objetivo
      loop Por muestra
        C->>P: procesar mono
        P-->>C: muestra L/R con ITD/ILD
      end
      C->>B: sumar salida estéreo
    end
```

## Fundamentación Matemática

Para $|\theta|\le\pi/2$, el ITD contralateral es $\Delta t=(r/c)(|\theta|+\sin|\theta|)$. Para el semiplano posterior, se usa $\theta'=\pi-|\theta|$ y $\Delta t=(r/c)(\theta'+\sin\theta')$. El máximo ocurre a $90^\circ$. Definimos el ángulo lateral efectivo $\theta_e=\min(|\theta|,\pi-|\theta|)$, de modo que vale cero al frente y atrás, y $\pi/2$ en los laterales. La frecuencia de corte ILD es $f_c=f_{max}-(f_{max}-f_{min})2\theta_e/\pi$, con $f_{min}=1500$ Hz y $f_{max}=18000$ Hz; así la sombra craneal aumenta hacia los laterales y no colorea el plano frontal/trasero. El coeficiente de un polo es $\alpha=e^{-2\pi f_c/f_s}$ y su recurrencia $y[n]=(1-\alpha)x[n]+\alpha y[n-1]$.

## Límites del Caso

No incluye HRIR medidas, formato SOFA, personalización por anatomía, seguimiento de cabeza ni pistas verticales espectrales. Estos requieren una decisión y datos acústicos separados.
