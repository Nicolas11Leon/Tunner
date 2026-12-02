# Caso de Uso 221: ChordSymbol y Cifrado de Números Romanos

## 1. Identificación y Resumen
- **ID:** `UC-221`
- **Título:** Parser Estricto de Cifrado de Acordes (`ChordSymbol`) y Analizador de Números Romanos (`RomanNumeral`)
- **Fase Asociada:** Fase 3 (Teoría Musical y Armonía Avanzada)
- **Autor / Mantenedor:** Equipo de Ingeniería Tunner

---

## 2. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    User["Musico / Estudiante / Sistema"] --> ParseChord["Parsear Cifrado de Acordes (Cmaj7/E, F#m7b5, Bb13#11)"]
    User --> AnalyzeRoman["Analizar Numero Romano (V7/ii, ii°, bVII) sobre Key"]
    ParseChord --> ChordSymbolModel["Entidad ChordSymbol (Raiz, Calidad, Extensiones, Alteraciones, Bajo)"]
    AnalyzeRoman --> RomanNumeralModel["Entidad RomanNumeral (Grado, Calidad, Inversion, Tonalidad Aplicada)"]
    ChordSymbolModel --> SpelledPitchList["Calculo de Notas Deletreadas (List<SpelledPitch>)"]
    RomanNumeralModel --> SpelledPitchList
```

---

## 3. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
    participant Caller as Cliente / Sistema
    participant Parser as ChordSymbol.parse()
    participant Chord as ChordSymbol
    participant Roman as RomanNumeral
    participant Key as Key

    Caller->>Parser: "F#m7b5"
    Parser->>Chord: Instancia con Root(F#), Quality(m7b5)
    Chord->>Chord: Computar notas deletreadas [F#, A, C, E]
    Caller->>Roman: RomanNumeral.parse("V7/ii", key: C major)
    Roman->>Key: Resolver tonica secundaria (ii = D minor -> A)
    Roman->>Roman: Construir acorde dominante secundario con septima
```

---

## 4. Precondiciones, Flujo Principal y Excepciones

### 4.1 Precondiciones
- El sistema de teoría base (`SpelledPitch`, `Interval`, `Key`) esta disponible y validado.
- La entrada de texto cumple con las nomenclaturas estandar de cifrado moderno y analisis harmonicoromano.

### 4.2 Flujo Principal
1. El usuario invoca `ChordSymbol.parse("Cmaj7/E")` o `RomanNumeral.parse("V7/ii")`.
2. El motor valida sintacticamente la cadena y extrae raiz, extensiones y bajo / tonalidad secundaria.
3. Se calculan las alturas precisas (`SpelledPitch`) respetando la ortografia diatonica exacta.
4. Se retorna la entidad inmutable con acceso a sus notas componentes y representacion canonica.

### 4.3 Flujos Alternativos y de Error
- **Cifrado malformado (ej. `"Hmaj7"` o `"C++"`)**: Lanza `FormatException` explicita.
- **Grado romano invalido (ej. `"X7"`)**: Lanza `FormatException` explicita.
