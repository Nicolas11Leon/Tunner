# Caso de Uso 234: DSL Validado, Ampliado y Compilable a Partitura

## 1. Resumen y Objetivos
Este caso de uso formaliza la evolución de Tunner DSL para soportar validación semántica estricta con diagnósticos precisos (línea, columna, mensaje), gramática ampliada (`track`, `key`, `meter`, `voice { ... }`, `tuplet`, `vel`, ligaduras y articulaciones como `staccato`, `accent`, `tenuto`), parseo de alturas mediante el codec canónico (`PitchConverter`), y compilación directa del AST a `FullSongScore` y `HierarchicalScore` exportable a MusicXML y MIDI.

## 2. Diagrama de Casos de Uso (Mermaid)
```mermaid
flowchart TD
    User["Musico / Desarrollador"] -->|Escribe Script DSL| Terminal["Studio Dsl Terminal / Parser"]
    Terminal -->|Lexer & Parser| AST["Arbol Sintactico (AST)"]
    AST -->|Validador Semantico| Diagnostics["Diagnosticos (Linea/Columna)"]
    AST -->|Compilador AST->Score| Score["FullSongScore / HierarchicalScore"]
    Score -->|Exportacion| MusicXML["MusicXML / MIDI"]
```

## 3. Diagrama de Flujo / Secuencia (Mermaid)
```mermaid
sequenceDiagram
    participant User as Usuario
    participant Parser as TunnerDslParser
    participant Validator as TunnerDslSemanticValidator
    participant Compiler as TunnerDslCompiler
    participant Score as FullSongScore

    User->>Parser: parse(sourceCode)
    Parser-->>Validator: TunnerDslParseResult (AST)
    Validator->>Validator: Valida duraciones, 1/0, alturas (PitchConverter)
    alt Errores Semanticos
        Validator-->>User: Lista de Diagnosticos con Linea/Columna
    else Semantica Valida
        Validator->>Compiler: compila AST a Partitura
        Compiler->>Score: genera FullSongScore
        Score-->>User: Partitura Compilable (MusicXML / MIDI)
    end
end
```

## 4. Precondiciones y Postcondiciones
- **Precondiciones:** Entrada de script en texto plano Tunner DSL.
- **Postcondiciones:** AST validado sin errores semánticos o generación de diagnósticos detallados; emisión exitosa de `FullSongScore`.

## 5. Flujos Principales y Alternativos
- **Flujo Principal:** El usuario ingresa un script válido, el parser genera el AST, el validador semántico aprueba la estructura usando `PitchConverter`, y el compilador produce un `FullSongScore` listo para reproducción y exportación.
- **Flujo Alternativo (Error Semántico):** Si se detecta duración negativa, división por cero (`1/0`), o altura inválida (e.g. `X99`), el validador emite diagnósticos claros con número de línea, columna y descripción, rechazando la compilación sin fallbacks silenciosos.
