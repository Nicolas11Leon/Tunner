# UC-295: Controlar panorama binaural simple en práctica con auriculares

## Objetivo

Aplicar el preset de práctica con auriculares y ajustar el azimut del panner C11 en las pistas de nota instrumental y toma de práctica.

## Actores

- Músico que practica con auriculares.
- Consola de matriz de audio.
- Servicio de matriz y motor C11.

## Diagrama de casos de uso

```mermaid
flowchart LR
  musician[Músico] --> preset((Aplicar preset binaural de práctica))
  musician --> azimuth((Ajustar azimut))
  musician --> rollback((Revertir preset))
  preset --> matrix[Servicio de matriz]
  azimuth --> matrix
  rollback --> matrix
  matrix --> native[Motor C11 por pista]
```

## Precondiciones

- El motor C11 está disponible para que el efecto se oiga en la salida nativa.
- El preset y la matriz están cargados; la matriz anterior se conserva para rollback.
- La etiqueta del efecto informa que es panorama binaural simple.

## Flujo principal

1. El músico aplica `Headphone Binaural Practice`.
2. El mapper establece enable=true y azimut 0° en la matriz.
3. El servicio persiste la matriz y envía el comando a `instrument_note` y `practice_take`.
4. El músico mueve el slider a un valor entre −180° y +180°.
5. El servicio persiste el nuevo valor y actualiza ambas pistas por FFI.
6. El motor suaviza el cambio en el render y produce salida estéreo.

## Diagrama de secuencia

```mermaid
sequenceDiagram
  actor Músico
  participant UI as Panel de audio
  participant Servicio as Matriz de audio
  participant Port as Puerto nativo
  participant C11 as Motor C11
  Músico->>UI: Aplicar preset binaural
  UI->>Servicio: applyAudioProfilePreset(preset)
  Servicio->>Servicio: mapear y persistir enabled=true, azimut=0°
  Servicio->>Port: setChannelBinauralPanner(instrument_note, true, 0°)
  Servicio->>Port: setChannelBinauralPanner(practice_take, true, 0°)
  Port->>C11: comando ABI 34 por pista
  Músico->>UI: Ajustar slider a θ
  UI->>Servicio: restoreMatrix(azimut=θ)
  Servicio->>Port: actualizar ambas pistas con θ
  Port->>C11: comando ABI 34 con rampa
  C11-->>Músico: salida estéreo espacializada
```

## Flujos alternativos y errores

- **Preset diferente:** establece enable=false; ambas pistas vuelven a bypass.
- **Rollback:** restaura enable y azimut previos en matriz y motor.
- **Matriz JSON antigua:** carga enable=false y azimut 0°.
- **Motor no disponible:** se conserva la preferencia, pero el fallback no se anuncia como espacializado.
- **Canal no permitido o azimut inválido:** no se envía comando; se conserva el último valor válido.

## Postcondiciones

- La matriz persistida coincide con el estado nativo solicitado.
- Ninguna pista DJ, master u otra pista recibe el panner por este preset.
- Bypass conserva la salida estéreo no procesada.
