# UC-292: Aplicar ducking entre pistas con sidechain

- **ID del Caso de Uso:** UC-292-DSP06-SIDECHAIN
- **Actor Primario:** Controlador del motor de audio
- **Actores Secundarios:** Motor C11, pista clave, pista objetivo
- **Estado:** Review

## Objetivo

Reducir automáticamente el nivel de una pista objetivo mientras una pista clave supera el umbral sidechain.

## Diagrama de casos de uso

```mermaid
flowchart LR
  Controller[Controlador de audio]
  Engine((Motor C11))
  Route((Configurar ruta sidechain))
  Params((Configurar umbral, ratio, ataque y release))
  Process((Detectar clave y atenuar objetivo))
  Controller --> Route
  Controller --> Params
  Engine --> Process
  Process -. consulta .-> Route
  Process -. utiliza .-> Params
```

## Precondiciones

1. Motor C11 creado con sample rate válido y pistas con índices dentro del máximo.
2. La señal clave y la pista objetivo están disponibles durante el callback.
3. La configuración cumple rangos de la especificación DSP-06.

## Flujo principal

1. El controlador publica la clave, parámetros y tiempos en la cola de comandos.
2. C aplica los comandos al drenar la cola al inicio del bloque.
3. El motor prepara cada pista en buffers preasignados.
4. Para cada muestra, el motor toma el pico estéreo de la clave y actualiza la envolvente exponencial.
5. Si la envolvente supera el umbral, el motor calcula reducción según ratio y multiplica L/R del objetivo.
6. La señal atenuada se suma a las rutas y envíos existentes.

## Diagrama de secuencia

```mermaid
sequenceDiagram
  participant UI as Controlador
  participant Q as Cola SPSC
  participant C as Grafo C11
  participant K as Buffer de clave
  participant T as Buffer objetivo
  UI->>Q: ruta + dinámica + tiempos
  C->>Q: drenar comandos al inicio de bloque
  C->>K: preparar señal y FX
  C->>T: preparar señal y FX
  loop cada frame
    C->>K: leer L/R del frame
    C->>C: detector, envolvente, ganancia
    C->>T: aplicar ganancia estéreo
    C->>C: sumar buses y envíos
  end
```

## Postcondiciones

- La reducción es idéntica para ambos canales del objetivo y no altera la fuente clave.
- Con clave por debajo del umbral, ratio 1:1 o sidechain deshabilitado, la salida coincide con la mezcla anterior dentro del error float.
- La ejecución termina en memoria/tiempo acotados y no realiza operaciones bloqueantes.

## Flujos alternativos y de error

- **A1: clave silenciosa/pausada:** el detector recibe cero; el release recupera la ganancia sin saltos.
- **A2: clave posterior en índice:** se consulta su buffer ya preparado; el resultado no depende del orden de mezcla.
- **E1: clave igual al objetivo o índice inválido:** el comando se rechaza/ignora y la configuración activa permanece.
- **E2: valor no finito o fuera de rango:** no se actualizan los parámetros.
- **E3: cola llena:** la cola mantiene su contrato existente; el contador de comandos descartados permite diagnóstico y el estado previo sigue activo.

## Reglas de negocio

- El sidechain está deshabilitado inicialmente.
- La detección es pre-fader/pan/mute en la clave y post-procesamiento de efectos.
- El ducking del objetivo ocurre antes de routing y sends.
