# Caso de Uso: Gestion de Canales de Audio Unificados y Perfiles Pro (`UC-270`)

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-270`
- **Nombre Canónico:** `Gestionar Canales de Audio Unificados y Perfiles Pro`
- **Fase Asociada:** `Fase 4`
- **Actor Principal:** `Estudiante / Músico Profesional`
- **Actores Secundarios:** `Hardware Micrófono / Sistema Operativo / Canvas UI`
- **Estado:** `Approved`

---

## 1. Descripción Breve y Propósito

Este caso de uso describe el flujo mediante el cual el usuario selecciona un perfil acústico especializado (por ejemplo, vocal, guitarra o cuerdas) y el sistema configura de forma determinista el motor de audio de ruta única (`NativeStudioAudioChannel`), optimizando la captura en tiempo real y garantizando retroalimentación visual fluida sin latencia perceptible.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    Actor((Musico / Estudiante))
    subgraph TunnerSystem ["Sistema Tunner (Monolito Local)"]
        UC270(["UC-270: Canales Unificados y Perfiles Pro"])
        AudioEngine(["NativeStudioAudioChannel"])
        ProfileDomain(["AudioProfile Domain Engine"])
        CanvasUI(["Canvas UI 60/120 FPS"])
    end
    Actor --> UC270
    UC270 --> AudioEngine
    UC270 --> ProfileDomain
    UC270 --> CanvasUI
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
1. El sistema de audio local y los permisos de hardware han sido concedidos.
2. `StudioCompositionRoot` ha inicializado correctamente el grafo de dependencias y el motor FFI.

### 3.2 Postcondiciones
1. El canal de audio opera exclusivamente sobre la ruta unificada.
2. El perfil acústico seleccionado aplica los umbrales de filtrado y sensibilidad correspondientes.
3. La interfaz visual refleja las mediciones en tiempo real a 60/120 FPS sin bloqueos.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Musico / Estudiante
    participant UI as Capa Presentación (Canvas UI)
    participant VM as TunerViewModel
    participant Audio as NativeStudioAudioChannel (Data)
    participant Domain as Dominio Acústico (AudioProfile)

    U->>UI: Selecciona perfil acústico (Preset Pro) y activa captura
    UI->>VM: Solicita cambio de perfil y apertura de canal
    VM->>Audio: Configura stream PCM y umbrales de Noise Gate
    Audio->>Domain: Valida frecuencias y rangos del perfil
    Domain-->>Audio: Confirmación de parámetros óptimos
    Audio-->>VM: Flujo de muestras PCM en tiempo real (Isolate)
    VM-->>UI: Actualiza ValueNotifier (sin re-render global)
    UI-->>U: Muestra afinación y espectro en tiempo real (< 10 ms)
```

---

## 5. Flujo Principal de Eventos (Happy Path)

1. **Paso 1:** El usuario selecciona un preset profesional (ej. Violín o Cuerdas) en la interfaz de Tunner.
2. **Paso 2:** `TunerViewModel` invoca al servicio unificado de canales de audio a través de `StudioCompositionRoot`.
3. **Paso 3:** `NativeStudioAudioChannel` configura la frecuencia de muestreo y los filtros DSP sin reiniciar el controlador de hardware.
4. **Paso 4:** El motor en Isolate procesa la señal acústica y emite mediciones puras de tono y cents.
5. **Paso 5:** La interfaz gráfica renderiza el feedback visual a 60/120 FPS con una latencia inferior a 10 ms.

---

## 6. Flujos Alternativos y Excepciones

### Flujo Alternativo A1: Cambio dinámico de preset durante la ejecución
- Si el usuario cambia de perfil acústico mientras el audio está activo, el sistema aplica los nuevos coeficientes de filtrado de forma transitoria sin interrumpir el stream PCM en curso.

### Flujo de Excepción E1: Fallo de acceso al dispositivo de hardware
- Si el micrófono se desconecta o el sistema operativo deniega el acceso, el sistema captura la excepción en la capa de infraestructura, notifica al usuario mediante un estado seguro en la UI y suspende el procesamiento sin generar caídas de la aplicación.

---

## 7. Criterios de Calidad y No Negociables Asociados

- **Latencia de Procesamiento:** $\le 10\text{ ms}$.
- **Consumo de CPU:** Uso no bloqueante, optimizado en Isolate dedicado.
- **Precisión Acústica:** Tolerancia de $\pm 1\text{ cent}$ en la estimación de frecuencia fundamental.
