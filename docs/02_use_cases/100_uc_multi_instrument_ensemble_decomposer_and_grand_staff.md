# Caso de Uso 100: Descomposicion Polifonica Multi-Instrumento mediante FFT Radix-2 y Gran Pentagrama SMuFL

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-100-FFT-MULTI-INSTRUMENT-GRAND-STAFF`
- **Nombre Canónico:** `Descomponer obras polifonicas o senales PCM mediante FFT Radix-2 en particellas instrumentales y sistema doble SMuFL`
- **Fase Asociada:** `Fase 8`
- **Actor Principal:** `Musico / Compositor / Estudiante`
- **Actores Secundarios:** `FftPolyphonicInstrumentDecomposer, SongDecomposerService, RealSheetMusicPainter`
- **Estado:** `Approved`

---

## 1. Descripción Breve y Propósito

Permite descomponer cualquier obra polifonica (texto con acordes, biblioteca precomputada eager o buffer PCM analizado con FFT Cooley-Tukey Radix-2 desde $A_0$ hasta $C_8$) en multiples particellas instrumentales con su clave real y transposicion escrita, renderizando acordes unificados y Gran Pentagrama (`InstrumentClef.grandStaff`) conforme a SMuFL.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    User(["Compositor / Musico"])
    subgraph TunnerSystem ["Tunner FFT & Grand Staff Engine"]
        UC1["Cargar biblioteca eager o senal PCM"]
        UC2["Ejecutar FFT Radix-2 (A0-C8) con cero alocaciones"]
        UC3["Repartir voces en ensamble multi-instrumento"]
        UC4["Visualizar particellas o Grand Staff SMuFL"]
    end
    User --> UC1
    User --> UC2
    UC2 --> UC3
    UC3 --> UC4
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
- Catalogo `InstrumentProfileEntity.standardInstruments` disponible offline.

### 3.2 Postcondiciones
- `SongPackage` generado con `instrumentParts`, `stemScores` y `measures` metricamente validos (`isValidMeasure == true`).

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Usuario
    participant S as SongDecomposerService
    participant FFT as FftPolyphonicInstrumentDecomposer
    participant P as RealSheetMusicPainter

    U->>S: decomposeAudioSamplesWithFft / decomposeForInstruments
    S->>FFT: decomposeSamplesToMeasures(samples)
    FFT-->>S: List<MeasureEntity> (A0..C8)
    S-->>U: SongPackage con particellas transpuestas
    U->>P: Renderiza en Grand Staff o clave individual
```

---

## 5. Flujo Principal de Eventos (Happy Path)
1. El motor precomputa de forma eager la biblioteca curada y las tablas de la FFT Radix-2.
2. Analiza las notas simultaneas y las reparte por tesitura y transposicion escrita ($m_{\text{escrito}} = m' - T$).
3. El usuario alterna entre el Guion Completo y cada particella en la vista de notacion.

---

## 6. Flujos Alternativos y Excepciones
- Si `slots` esta vacio, se usa el ensamble canonico por defecto (`Duo Solista y Piano`).

---

## 7. Criterios de Calidad y No Negociables Asociados
- Cero lazy computation, cero mocks en pruebas de DSP y cero emojis en codigo/docs.
