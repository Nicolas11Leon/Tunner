# Caso de Uso 289: Controlar streaming local con seek y loop

## Metadatos del Documento
- **ID del Documento:** `DOC-USECASE-2026-289`
- **Título Oficial:** Controles seguros de streaming local por generación
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Tunner Core Team

## Resumen
Un usuario reproduce WAV o FLAC local y puede saltar a otra posición o activar loop sin bloquear el audio ni oír muestras de una posición anterior.

## Precondiciones
- Motor y pista inicializados.
- Worker file-backed activo y el formato aceptado por miniaudio.

## Postcondiciones
- El decoder avanza a la posición solicitada dentro del worker.
- El callback consume solo el PCM de la generación vigente o emite silencio por underflow.
- EOF/error queda expuesto mediante el estado del stream.

## Diagrama Formal de Caso de Uso
```mermaid
flowchart TD
    User[Músico] --> Control[Solicitar seek o loop]
    Control --> Epoch[Publicar generación y control atómico]
    Epoch --> Worker[Worker único del decoder]
    Worker --> Seek[Aplicar seek / decodificar bloque]
    Seek --> Ring[Publicar PCM de generación vigente]
    Ring --> Callback[Callback acepta solo generación vigente]
    Callback --> Output[Audio o silencio por underflow]
    Worker --> EOF{EOF}
    EOF -->|loop activo| Seek
    EOF -->|loop inactivo| State[Estado EOF]
```

## Flujo Principal
1. El usuario solicita una posición absoluta en frames o cambia loop.
2. La infraestructura publica la orden sin invocar miniaudio en el hilo de control.
3. La orden de seek abre una generación nueva; el callback deja de consumir el ring anterior.
4. El worker aplica seek, lee un bloque y publica PCM de la generación activa.
5. El callback mezcla los frames disponibles sin esperar.

## Flujos Alternativos y de Error
- **Seek fuera de rango:** rechazar la petición sin alterar el estado vigente.
- **Decoder inválido/corrupto:** informar error sin bloquear render.
- **Loop activo al EOF:** el worker busca el inicio y continúa en una nueva generación.
- **Stop durante seek:** worker observa stop, termina y libera recursos tras join fuera del callback.

## Diagrama de Secuencia
```mermaid
sequenceDiagram
    actor User as Usuario
    participant API as API de control
    participant Worker as Worker nativo
    participant Decoder as ma_decoder
    participant Ring as Ring SPSC
    participant Audio as Callback
    User->>API: seek(frame) / set loop
    API->>Worker: publicar control y generación
    Audio->>Ring: comprobar generación
    Ring-->>Audio: descartar PCM anterior y emitir silencio
    Worker->>Decoder: seek_to_pcm_frame(frame)
    Worker->>Decoder: read_pcm_frames
    Decoder-->>Worker: bloque PCM
    Worker->>Ring: publicar bloque etiquetado
    Audio->>Ring: consumir generación vigente
    Ring-->>Audio: PCM
```
