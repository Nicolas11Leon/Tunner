# Spike 004: Balistica del Vumetro Maestro y Ciclo de Vida del Bucle

- **ID del Documento:** `DOC-SPIKE-2026-004`
- **Estado:** Aprobado
- **Fecha de Creacion:** 2026-11-30
- **Hallazgo asociado:** I4 (#403), regresion sobre A2-US-1.4 (`DOC-SPIKE-2026-003`)
- **Componente:** `lib/core/audio/infrastructure/studio_audio_device_matrix_service.dart`

---

## 1. Resumen

El bucle del vumetro maestro (`Timer.periodic` de 33 ms) presentaba cuatro defectos: ignoraba el modo `headless`; la grabacion maestra lo mantenia vivo en silencio emitiendo ~30 eventos/s con el mismo valor cero; `stopMasterRecording` bajaba `isMasterRecording` despues de `await stopCapture()`; y las constantes de balistica estaban sin derivar (el comentario declaraba "~20 dB/s" para un factor que produce -42.8 dB/s).

## 2. Derivacion de constantes

### 2.1 Periodo del bucle
$T = 33\ \text{ms}$, por lo que $f_{tick} = 1/T \approx 30.3\ \text{Hz}$. Es la mitad de la tasa de refresco de una pantalla de 60 Hz: el vumetro es una lectura visual que no necesita mayor resolucion temporal y asi no compite con el ciclo de pintado.

### 2.2 Caida RMS por tick
Release exponencial discreto $\text{RMS}_{n+1} = d\,\text{RMS}_n$ con $d = 0.85$.

- Por tick: $20\log_{10}(0.85) = -1.411\ \text{dB}$.
- Por segundo: $n = 1/T = 30.3$ ticks, $d^{n} = e^{30.3\ln 0.85} = e^{-4.924} \approx 7.3\times10^{-3}$, es decir $20\log_{10}(7.3\times10^{-3}) \approx -42.8\ \text{dB/s}$.
- Constante de tiempo: $\tau = -T/\ln d = 0.033/0.1625 \approx 0.203\ \text{s}$. La lectura cae $\approx 8.7$ dB en $\tau$ y 60 dB en $\approx 1.4\ \text{s}$.

El valor `0.85` se conserva; se corrige el comentario ("~20 dB/s" era incorrecto: $0.85^{30}\approx 7.6\times10^{-3}$, es decir $-42$ dB/s).

### 2.3 Caida del pico
Antes: constante `-1.5 dB` por tick ($\approx -45.5\ \text{dB/s}$), distinta de la ley del RMS. Ahora se deriva del mismo factor: $\Delta_{peak} = -20\log_{10}(d) = 1.411\ \text{dB}$ por tick, de modo que pico y RMS descienden con la misma pendiente.

### 2.4 Umbral de silencio
$10^{-4}$ lineal $= 20\log_{10}(10^{-4}) = -80\ \text{dBFS}$. Un PCM de 16 bits tiene un LSB de $2^{-15} \approx 3.05\times10^{-5}$ ($-90.3$ dBFS); $-80$ dBFS equivale a unos 3 LSB, por debajo de lo apreciable en un medidor visual.

### 2.5 Suelos del pico
- $-96\ \text{dBFS}$: rango dinamico teorico de 16 bits, $6.02 \times 16 = 96.3\ \text{dB}$, redondeado; coincide con `StudioMasterAudioMixer.dbFromLinearGain`.
- $-90\ \text{dBFS}$: frontera bajo la cual el pico se fija directamente en el suelo para evitar un descenso asintotico sin significado visual (aprox. 1 LSB de 16 bits).

## 3. Reglas de ciclo de vida

1. El bucle no arranca en modo `headless` (`isHeadless`): sin vumetro visual no hay razon para un temporizador periodico.
2. Solo la senal por encima de $-80$ dBFS arranca el bucle. La grabacion maestra ya no lo mantiene vivo; el bucle termina al decaer a cero aun grabando.
3. Cada tick compara la lectura nueva con la anterior (`StudioStereoLevelMeterData` ahora tiene igualdad por valor) y emite solo si cambio.
4. `stopMasterRecording` baja `isMasterRecording` antes de esperar a `stopCapture()`, de modo que `processMasterStereoSamples` ya no llama a `appendStereoSamples` durante la finalizacion del archivo.

## 4. Verificacion

`test/core/audio/i4_master_meter_loop_lifecycle_test.dart` cubre: headless (con senal y con grabacion), grabacion en silencio, parada del bucle sin eventos duplicados, pendiente de caida ($30 \times -1.411 \approx -42.3\ \text{dB}$ en 30 ticks) y orden de parada con una captura de `stopCapture` diferido. Cinco de las seis pruebas fallan sobre el codigo previo.
