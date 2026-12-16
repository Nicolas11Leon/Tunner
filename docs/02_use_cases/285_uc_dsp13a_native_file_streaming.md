# Caso de Uso 285: Decodificar pista local con memoria acotada

## Metadatos del Documento
- **ID del Documento:** `DOC-USECASE-2026-285`
- **Título Oficial:** Productor nativo de PCM desde archivo con memoria acotada
- **Estado:** Review
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner Core Team

## Resumen
El motor reproduce archivos locales largos decodificándolos por bloques en segundo plano y transfiriendo muestras por un ring acotado al callback de audio.

## Precondiciones
- El motor está inicializado y la pista seleccionada es válida.
- El formato del archivo está soportado por miniaudio y el sistema tiene permisos de lectura.

## Postcondiciones
- El callback recibe PCM disponible o silencio por underflow.
- Al parar, el trabajador termina antes de liberar decoder y buffers.
- EOF/error queda representado en el estado de la pista.

## Diagrama Formal de Caso de Uso
```mermaid
flowchart TD
    User[Músico] --> Start[Solicitar reproducción de archivo]
    Start --> Producer[Productor nativo en segundo plano]
    Producer --> Decoder[Leer y decodificar bloque PCM]
    Decoder --> Ring[Publicar al ring SPSC acotado]
    Ring --> Callback[Callback consume sin bloquear]
    Callback --> Output[Audio de salida o silencio por underflow]
    Producer --> EOF[Informar EOF o error]
```

## Flujo Principal
1. El propietario abre el archivo e inicia el productor fuera del callback.
2. El productor lee un bloque fijo de PCM.
3. Publica el bloque que quepa en el ring; si está lleno, cede CPU al SO hasta que haya espacio o se solicite stop.
4. El callback extrae frames disponibles y completa el bloque con silencio si hay underflow.
5. El productor informa EOF después de publicar los frames finales.

## Flujos Alternativos y de Error
- **Archivo inválido:** informar error y liberar decoder/buffers.
- **Ring lleno:** esperar sin busy-wait; nunca bloquear el callback.
- **Stop durante espera:** despertar o finalizar la espera acotada, unir el hilo y liberar recursos.
- **Underflow:** renderizar silencio sin esperar al productor.

## Diagrama de Secuencia
```mermaid
sequenceDiagram
    actor User as Usuario
    participant Owner as Propietario de pista
    participant Worker as Productor
    participant Decoder as ma_decoder
    participant Ring as Ring SPSC
    participant Audio as Callback
    User->>Owner: reproducir archivo
    Owner->>Worker: iniciar fuera del callback
    loop Mientras existan frames
        Worker->>Decoder: read_pcm_frames(bloque fijo)
        Decoder-->>Worker: frames PCM
        Worker->>Ring: publicar frames disponibles
        Audio->>Ring: consumir frames
        Ring-->>Audio: PCM disponible
    end
    Decoder-->>Worker: EOF/error
    Worker-->>Owner: estado terminal
    User->>Owner: detener
    Owner->>Worker: solicitar stop y despertar
    Worker-->>Owner: hilo terminado
    Owner->>Decoder: liberar recursos
```
