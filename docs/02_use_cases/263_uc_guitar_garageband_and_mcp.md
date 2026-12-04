# Caso de Uso 103: Estudio Tactil de Guitarra (Estilo GarageBand) y Modulo MCP Dedicado

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-103-MY-GUITAR-GARAGEBAND-MCP`
- **Nombre Canónico:** `Ejecutar acordes, rasgueos y arpegios en guitarra virtual estilo GarageBand y exponer herramientas via MCP`
- **Fase Asociada:** `Fase 8`
- **Actor Principal:** `Guitarrista / Compositor / Agente MCP`
- **Actores Secundarios:** `GuitarStudioEngine, GuitarGarageBandStudioWidget, GuitarMcpModule`
- **Estado:** `Approved`

---

## 1. Descripción Breve y Propósito

Incorpora un estudio interactivo de guitarra inspirado en *My Guitar / GarageBand* con tiras de acordes (*Chord Strips*), rasgueo progresivo por cuerda, arpegios automaticos, selector de cejilla (*Capo 0..7*) y afinaciones alternativas (`Standard`, `Drop D`, `DADGAD`, `Open G`), junto con un modulo MCP dedicado (`guitar`) que sirve como plantilla estandar para futuros instrumentos individuales.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    User(["Guitarrista / Agente IA"])
    subgraph TunnerSystem ["Tunner My Guitar & MCP"]
        UC1["Seleccionar afinacion y Capo (0..7)"]
        UC2["Rasguear o arpegiar Chord Strips en UI"]
        UC3["Convertir progresion a partitura MeasureEntity"]
        UC4["Invocar herramientas MCP de guitarra"]
    end
    User --> UC1
    User --> UC2
    UC2 --> UC3
    User --> UC4
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
- `GuitarStudioEngine` disponible en Dart puro y `GuitarMcpModule` registrado en `McpRegistry`.

### 3.2 Postcondiciones
- Las digitaciones de 6 cuerdas generan frecuencias exactas con desplazamiento de capo ($\Delta f = 2^{\text{capo}/12}$), compases metricamente validos y audio PCM sin clipping.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Usuario / Cliente MCP
    participant MCP as GuitarMcpModule
    participant E as GuitarStudioEngine

    U->>MCP: tools/call guitar.get_chord_voicing (chord: "C", capo: 2)
    MCP->>E: resolveChordNotes("C", capo: 2)
    E-->>MCP: Cuerdas, trastes, notas MIDI y frecuencias Hz
    MCP-->>U: Respuesta JSON estructurada
```

---

## 5. Flujo Principal de Eventos (Happy Path)
1. El usuario abre el estudio *My Guitar* o consulta el recurso `tunner://guitar/chords` via MCP.
2. Elige afinacion y capo; rasguea tiras de acordes o activa un patron de arpegio.
3. El motor calcula las notas exactas de cada cuerda, dispara la sintesis polifonica con retardo de rasgueo y puede exportar la progresion a partitura.

---

## 6. Flujos Alternativos y Excepciones
- Si el acorde solicitado no existe en el diccionario estandar, `guitar.get_chord_voicing` retorna `McpErrorCodes.invalidParams` con la lista de acordes validos.

---

## 7. Criterios de Calidad y No Negociables Asociados
- Cero dependencias externas, 100% offline-first y cero emojis en codigo/docs.
