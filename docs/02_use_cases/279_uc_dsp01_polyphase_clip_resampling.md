# Caso de Uso 279: Remuestrear clips con calidad bandlimitada

- **ID del Caso de Uso:** `UC-279-DSP01-POLYPHASE-CLIP-RESAMPLING`
- **Nombre Canónico:** Remuestrear clips PCM en el motor de audio
- **Fase Asociada:** Global
- **Actor Principal:** Motor de audio C11
- **Actores Secundarios:** Sistema operativo, dispositivo de salida
- **Estado:** Draft

## 1. Descripción Breve y Propósito

El motor reproduce clips PCM a la frecuencia del dispositivo y al rate elegido sin introducir alias al reducir la frecuencia efectiva.

## 2. Diagrama de Caso de Uso

```mermaid
flowchart LR
    Engine((Motor C11))
    subgraph Tunner["Tunner local"]
      UC["UC-279 Remuestrear clips PCM"]
      Table["Tabla polifásica precomputada"]
      Kernel["Kernel SIMD / escalar"]
      Mixer["Mezclador de clips"]
    end
    Engine --> UC
    UC --> Table
    UC --> Kernel
    Kernel --> Mixer
```

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
1. Motor inicializado con tabla disponible o fallback lineal seguro.
2. Clip con buffers PCM válidos, frecuencia fuente positiva y cursor dentro del rango.
3. El callback recibe un bloque dentro de su capacidad configurada.

### 3.2 Postcondiciones
1. El bloque contiene muestras finitas de ganancia DC normalizada.
2. Cuando el paso supera uno, componentes sobre Nyquist de salida se atenúan.
3. El cursor, loop, fade y estado de clip conservan sus reglas previas.

## 4. Diagrama de Flujo y Secuencia

```mermaid
sequenceDiagram
  autonumber
  participant OS as Callback del dispositivo
  participant Engine as Motor C11
  participant Table as Tabla de fases/cutoffs
  participant Kernel as Kernel SSE2/NEON/escalar
  participant Mixer as Mezclador
  OS->>Engine: Renderizar bloque PCM
  Engine->>Engine: Calcular paso efectivo y posición fraccional
  Engine->>Table: Seleccionar cutoff y fase precalculados
  Table-->>Kernel: Coeficientes y taps
  Kernel->>Mixer: Muestra bandlimitada por canal
  Mixer-->>OS: Bloque PCM
```

## 5. Flujo Principal de Eventos
1. El callback obtiene la posición y el paso de cada clip activo.
2. El motor selecciona la fila de cutoff y fase más cercanas.
3. El kernel carga muestras con borde seguro y acumula 28 taps.
4. El motor aplica envolvente y ganancia existentes, avanza el cursor y mezcla.

## 6. Flujos Alternativos y Excepciones
- **A1, loop activo:** taps que cruzan el final continúan desde el comienzo.
- **A2, paso unitario:** se usa la tabla sinc de cutoff cercano a uno.
- **E1, clip corto:** índices se envuelven en loop o se extienden por el borde fuera de loop.
- **E2, tabla ausente:** se conserva el kernel lineal y se evita toda reserva en callback.

## 7. Criterios de Calidad
- El callback no bloquea ni reserva memoria.
- Rechazo de alias y tolerancia SIMD/escalar definidos en el plan DSP-01.
- Cero lecturas fuera de límites y sin nuevos ciclos de dependencias.
