# UC-293: Consultar el periodo de búfer estimado del motor C11

- **ID del Caso de Uso:** UC-293-DSP10-LATENCY-METRICS
- **Actor Primario:** Músico / operador de audio
- **Actor Secundario:** Interfaz de Tunner Studio, servicio de matriz, adaptador FFI y motor C11
- **Estado:** Review

## 1. Descripción

El operador consulta qué periodo de callback configuró C11 y qué periodo interno de playback reporta miniaudio. Tunner convierte frames a milisegundos usando la tasa de la misma fuente e identifica el resultado como una estimación de periodo, no como latencia física medida.

## 2. Diagrama de casos de uso

```mermaid
flowchart LR
  operator[Operador de audio]
  status[Barra de estado]
  console[Consola maestra]
  matrix[Servicio de matriz]
  native[Adaptador FFI]
  engine[Motor C11 y miniaudio]
  operator --> status
  operator --> console
  status --> matrix
  console --> matrix
  matrix --> native
  native --> engine
  engine --> native
  native --> matrix
```

## 3. Precondiciones y postcondiciones

### Precondiciones

- La aplicación está abierta y la barra o consola se construye.
- Puede existir un motor nativo; su ausencia es un resultado permitido.

### Postcondiciones

- La UI muestra configuración C11 y, si existe, datos playback reportados por el backend.
- El periodo se calcula con tasa y frames de una sola fuente.
- No se presenta el resultado como latencia round-trip ni se altera el audio.

## 4. Flujo principal

1. El operador abre la barra de estado o la consola maestra.
2. El servicio de matriz solicita al puerto nativo un snapshot acotado.
3. El adaptador FFI asigna el resultado al DTO de dominio.
4. El lector C obtiene los campos entre dos lecturas de secuencia y completa el snapshot solo si es consistente.
5. El servicio elige el periodo playback reportado o, si no existe, el callback configurado.
6. El formateador calcula `1000 * frames / sampleRate`.
7. La UI muestra frames, tasa, milisegundos estimados y fuente.

## 5. Flujo alternativo / errores

- **A1 — Motor no disponible:** se muestra “datos C11 no disponibles”; no se etiqueta la configuración declarativa como hardware activo.
- **A2 — Dispositivo detenido o backend sin datos:** se muestra la configuración del callback con fuente explícita o un estado “no disponible”.
- **A3 — Publicación concurrente:** el lector no espera ni reintenta; muestra dato no disponible hasta la siguiente reconstrucción ordinaria de UI.
- **A4 — Tasa o frames igual a cero:** no se calcula división y se informa dato no disponible.

## 6. Diagrama de secuencia

```mermaid
sequenceDiagram
  actor Operador
  participant UI as Barra / Consola
  participant Matrix as Servicio de matriz
  participant FFI as Puerto FFI
  participant C as Motor C11
  Operador->>UI: Consultar configuración de audio
  UI->>Matrix: latencyMetrics
  Matrix->>FFI: readLatencyInfo()
  FFI->>C: tunner_engine_read_latency_info(out)
  C->>C: lectura única entre secuencias
  alt snapshot consistente
    C-->>FFI: configuración y playback disponibles
    FFI-->>Matrix: DTO
    Matrix->>Matrix: seleccionar fuente y estimar 1000*N/fs
    Matrix-->>UI: periodo y procedencia
    UI-->>Operador: Mostrar “periodo estimado”
  else sin motor, datos ausentes o publicación concurrente
    C-->>FFI: snapshot indisponible
    FFI-->>Matrix: estado no disponible/configuración
    Matrix-->>UI: estado con procedencia
    UI-->>Operador: Mostrar disponibilidad sin afirmar latencia
  end
```

## 7. Reglas de negocio

- **RN-01:** No mezclar frames de callback con tasa de dispositivo playback ni viceversa.
- **RN-02:** Un único intento de lectura mantiene el consumo acotado.
- **RN-03:** El periodo estimado excluye las latencias no medidas de hardware/software.
