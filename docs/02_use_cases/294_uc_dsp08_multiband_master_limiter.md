# UC-294: Limitador Look-Ahead Multibanda Opcional en Bus Maestro C11

- **ID:** `UC-294`
- **Issue Relacionada:** `#655` (`[DSP-08][P2]`)
- **Actor Principal:** Musico / Ingeniero de Masterizacion / Servicio `StudioAudioDeviceMatrixService`
- **Precondiciones:**
  1. `TunnerAudioEngine` inicializado con frecuencia de muestreo valida (`44100`, `48000` o `96000 Hz`).
  2. Limitador maestro habilitado (`enabled = 1`).
- **Postcondiciones:**
  1. Cuando `multiband_enabled = 0`, el bus maestro opera en modo broadband identico al comportamiento previo.
  2. Cuando `multiband_enabled = 1`, la senal se procesa por 3 bandas LR4 compartiendo la ventana de `5 ms` y respetando el techo `ceiling_linear`.

---

## Diagrama de Casos de Uso

```mermaid
flowchart LR
    User(["Usuario / Preset"]) --> Toggle["Activar o desactivar modo multibanda"]
    Toggle --> Sync["Sincronizar configuracion via cola SPSC"]
    Sync --> Engine["Procesar bus maestro C11"]
    Engine --> Broadband["Modo broadband look-ahead 5 ms"]
    Engine --> Multiband["Modo multibanda LR4 3-bandas + guard comun"]
```

---

## Diagrama de Secuencia / Flujo RT

```mermaid
sequenceDiagram
    participant UI as Panel / MatrixService
    participant FFI as NativeAudioEngineFfi
    participant Q as Cola SPSC Lock-Free
    participant RT as Callback RT C11

    UI->>FFI: setMasterLimiterMultiband(enabled: true)
    FFI->>Q: enqueue(TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND, u1=1)
    RT->>Q: drain_commands()
    RT->>RT: reset/configure crossover LR4 y bandas
    loop Por cada muestra del bloque
        RT->>RT: Split LR4 (Low + AP2, Mid, High)
        RT->>RT: Look-ahead 5ms por banda (stereo-linked)
        RT->>RT: Recombinar bandas + guard comun sample-peak
    end
```

---

## Flujo Principal

1. El usuario o un preset activa `masterLimiterMultibandEnabled = true` desde `AudioHyperPersonalizationPanel` o `StudioAudioDeviceMatrixService`.
2. El servicio persiste el estado en `AudioDeviceMatrixEntity` y envia `TUNNER_CMD_SET_MASTER_LIMITER_MULTIBAND` mediante la cola SPSC sin bloqueos.
3. El hilo de audio drena el comando al inicio del siguiente bloque, inicializa los filtros LR4/AP2 a la frecuencia de muestreo activa y habilita `multiband_enabled = 1`.
4. En cada muestra, el limitador divide la senal estereo en 3 bandas, aplica el retardo y deteccion look-ahead independiente por banda, recombina las salidas limitadas y aplica el guard comun para garantizar el techo sample-peak.

## Flujos Alternativos y de Error

- **A1 (Modo desactivado por defecto):** Si `multiband_enabled == 0`, se omite el crossover y las bandas, ejecutando el camino broadband directo con `0` costo adicional.
- **E1 (Frecuencia de muestreo no estandar / comando invalido):** Las frecuencias de cruce se acotan por debajo de Nyquist (`0.45 * sr`) y la configuracion se sanea de forma determinista sin asignaciones ni excepciones.
