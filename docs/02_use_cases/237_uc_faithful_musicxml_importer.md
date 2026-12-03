# Caso de Uso: UC-237 - Importar Partitura MusicXML Fiel

- **ID del Caso de Uso:** `UC-237-FAITHFUL-MUSICXML-IMPORTER`
- **Nombre Canónico:** Importar Partitura MusicXML Fiel
- **Fase Asociada:** Fase 2 / Auditoría 2 (A2-US-5.1)
- **Actor Principal:** Músico / Estudiante
- **Actores Secundarios:** Sistema de Ingesta Universal Tunner
- **Estado:** Approved

---

## 1. Descripción Breve y Propósito
Permite al usuario importar archivos MusicXML (`.musicxml`, `.xml`) y comprimidos (`.mxl`) preservando exactamente la ortografía enarmónica de las notas, la transposición instrumental, la precisión rítmica de tuplas y compases complejos, y la estructura de tempo.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    Actor((Músico / Estudiante))
    subgraph TunnerSystem ["Sistema Tunner (Monolito Local)"]
        UC237(["UC-237: Importar MusicXML Fiel"])
        Parser["MusicXmlScoreParser / CompressedMusicXmlParser"]
        Domain["SpelledPitch / TempoMap / ScoreTree"]
    end
    Actor --> UC237
    UC237 --> Parser
    Parser --> Domain
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
1. El archivo de entrada es un archivo MusicXML válido o `.mxl`.

### 3.2 Postcondiciones
1. Se genera un `ParsedScoreResult` con la ortografía, transposición, tuplas y tempos correctos.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Músico
    participant UI as ScoreImportTabView
    participant Service as UniversalScoreImporterService
    participant Parser as MusicXmlScoreParser
    participant Domain as SpelledPitch / TempoMap

    U->>UI: Selecciona archivo MusicXML / .mxl
    UI->>Service: parseScoreData(bytes, fileName)
    Service->>Parser: Decodifica DOM XML y metadatos
    Parser->>Domain: Construye SpelledPitch y TempoMap fiel
    Domain-->>Parser: Partitura jerárquica validada
    Parser-->>Service: ParsedScoreResult
    Service-->>UI: Retorna partitura lista para estudio
    UI-->>U: Muestra partitura renderizada con fidelidad total
```

---

## 5. Flujo Principal de Eventos (Happy Path)
1. El usuario selecciona el archivo de partitura.
2. El sistema valida y parsea el archivo extrayendo notas enarmónicas, transposiciones, tuplas y tempos.
3. El sistema presenta la partitura sin pérdida de fidelidad teórica.

---

## 6. Flujos Alternativos y Excepciones
- Si el archivo está corrupto o mal formado, se lanza una excepción `FormatException` informativa.
