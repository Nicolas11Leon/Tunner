# Caso de Uso 232: ABC con Alteraciones por Compas, Armadura y Grupos Irregulares

## 1. Identificacion y Resumen
- **ID:** `UC-232`
- **Titulo:** Decodificacion y Serializacion Fiel de Notacion ABC con Maquina de Estados de Alteraciones por Compas, Armaduras Modales y Grupos Irregulares sobre PPQ 960
- **Fase Asociada:** Fase 5 (Epica P5 - Formatos de Intercambio y Notacion Profesional, Historia A2-US-5.5 / Issue #354)
- **Autor / Mantenedor:** Equipo de Ingenieria Tunner

---

## 2. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    User["Musico / Sistema Importador-Exportador"] --> ImportAbc["Importar Partitura ABC (.abc)"]
    User --> ExportAbc["Exportar Partitura a ABC (.abc)"]

    ImportAbc --> ParseKey["Resolver Armadura K: y Modos (Major, Minor, Dor, Phr, Lyd, Mix, Loc)"]
    ParseKey --> TrackBarAcc["Rastrear Alteraciones por Compas y (step, octave) hasta barra |"]
    TrackBarAcc --> ParseTuplets["Decodificar Tuplas (p, (p:q, (p:q:r sobre PPQ = 960"]
    ParseTuplets --> EmitScore["Construir HierarchicalScore con keySignatureFifths y keyMap"]

    ExportAbc --> ResolveKey["Emitir Cabecera K: y Cambios Inline [K:...]"]
    ResolveKey --> EmitNaturals["Emitir Becuadro (=) y Omitir Redundantes segun Estado de Compas"]
    EmitNaturals --> EmitTuplets["Detectar y Serializar Grupos Irregulares (3 / (5 desde PPQ 960"]
```

---

## 3. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
    participant Caller as Cliente / Roundtrip
    participant Parser as AbcScoreParser
    participant KeyEngine as Key / KeyMap
    participant Exporter as CanonicalAbcExporter

    Caller->>Parser: parseScoreData(bytes, fileName)
    Parser->>KeyEngine: Parsear K: (ej. F, Bb, Am, Ddor) a fifths y KeyMode
    loop Por cada compas separado por |
        Parser->>Parser: Reiniciar barAccidentals[(step, octave)]
        loop Token en compas
            alt Marcador de tupla (p[:q[:r]]
                Parser->>Parser: Activar factor racional q/p para r elementos
            else Nota o acorde
                Parser->>Parser: Resolver alteracion: explicita -> barAccidentals[(step, octave)] -> keyAccidentals[step]
                Parser->>Parser: Calcular duracion en PPQ 960 con acumulador racional
            end
        end
        Parser->>Parser: Construir MeasureEntity con keySignatureFifths
    end
    Parser-->>Caller: ParsedScoreResult(HierarchicalScore)

    Caller->>Exporter: exportScore(score)
    Exporter->>Exporter: Emitir K: inicial desde keySignatureFifths / keyMap
    loop Por cada compas y flujo (staff, voice)
        Exporter->>Exporter: Inicializar barAlterState desde armadura del compas
        Exporter->>Exporter: Agrupar duraciones no binarias en tuplas (3, (5, etc.
        Exporter->>Exporter: Emitir =, ^, ^^, _, __ solo si alter != estado efectivo y actualizar barAlterState
    end
    Exporter-->>Caller: Cadena ABC canonica verificable en ida y vuelta
```

---

## 4. Precondiciones y Postcondiciones

### Precondiciones
1. La entrada de importacion es un flujo UTF-8 valido en notacion ABC con cabeceras minimas (`X:`, `K:` o extension `.abc`).
2. La entrada de exportacion es un `HierarchicalScore` valido con notas codificadas mediante `CanonicalPitchNotationCodec`.

### Postcondiciones
1. Cada `MeasureEntity` importado posee su `keySignatureFifths` exacto (`-7..7`) y `HierarchicalScore.keyMap` conserva el `KeyMode` cuando aplica.
2. Las alteraciones accidentales persisten por `(step, octave)` dentro del compas hasta un nuevo accidental explicito o hasta la barra de compas `|`.
3. Al exportar a ABC, cualquier desviacion respecto a la armadura o al estado previo en el compas (incluido el retorno al estado natural con `=`) emite el prefijo correcto para garantizar ida y vuelta sin perdida de altura.
4. Los grupos irregulares `(3`, `(3:2:3`, `(5` se representan con precision exacta en `PPQ = 960` (`ticksPerQuarter = 960`, `schemaVersion = 2`) y se re-exportan como tuplas validas.

---

## 5. Flujo Principal y Flujos Alternativos / de Error

### Flujo Principal
1. `AbcScoreParser` procesa las cabeceras (`T:`, `C:`, `M:`, `L:`, `Q:`, `K:`) resolviendo `fifths`, `KeyMode` y mapa de alteraciones de armadura.
2. En cada compas separado por `|`, se procesan campos inline `[M:...]`, `[L:...]`, `[K:...]` y se reinicia `barAccidentals`.
3. El escaner secuencial lee marcadores de tupla `(p[:q[:r]]`, acordes `[...]` y notas/silencios individuales, calculando ticks exactos en PPQ 960 y aplicando la maquina de estados de alteraciones por `(step, octave)`.
4. Si la partitura contiene tuplas o duraciones fuera de la rejilla legacy `1/16`, la salida usa `schemaVersion = 2` y `ticksPerQuarter = 960`; de lo contrario mantiene compatibilidad con `ticksPerQuarter = 4`.
5. `CanonicalAbcExporter` normaliza las duraciones a PPQ 960, detecta secuencias de tuplas, mantiene `barAlterState` por `(step, octave)` inicializado con la armadura del compas y emite `=` cuando la nota natural cancela un sostenido o bemol activo.

### Flujos Alternativos y de Error
- **Tuplas sin `q` o `r` explicitos:** Se aplican valores canonicos segun metro simple/compuesto (`(3 -> 3:2:3`, `(5 -> 5:4:5` en compas simple, `(2 -> 2:3:2`).
- **Parentesis de ligadura de expresion `(CDE)` sin digito inicial:** No coinciden con el patron de tupla `\((\d+)` y se omiten de forma segura sin alterar duraciones.
- **Denominadores cero o tuplas degeneradas (`p = 0` o `q = 0`):** Se protegen mediante guardas sin lanzar excepciones de division por cero.
- **Compases vacios o incompletos:** Se completan con silencios canonicos para preservar `isValidMeasure`.
