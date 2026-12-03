# Caso de Uso 229: Exportador MusicXML 4.0 Valido contra XSD

## 1. Identificacion y Resumen
- **ID:** `UC-229`
- **Titulo:** Serializacion de Partituras (`HierarchicalScore`, `SongPackage` y `FullSongScore`) a MusicXML 4.0 Conforme a XSD
- **Fase Asociada:** Fase 5 (Fidelidad Notacional e Interoperabilidad Universal)
- **Autor / Mantenedor:** Equipo de Ingenieria Tunner

---

## 2. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    Actor["Musico / Editor de Partituras / Servidor MCP"] --> ExportHierarchical["Exportar HierarchicalScore o SongPackage a MusicXML 4.0"]
    Actor --> ExportFull["Exportar FullSongScore Multiparte a MusicXML 4.0"]
    ExportHierarchical --> MetricSplit["Particionar Figuras por Compas y Duracion Ligada"]
    ExportFull --> MetricSplit
    MetricSplit --> AccidentalState["Resolver Estado de Alteraciones y Becuadros por Compas"]
    AccidentalState --> StrictXml["Serializar Nodos en Orden Estricto XSD 4.0"]
    StrictXml --> XsdValidation["Validar contra Esquema MusicXML 4.0 XSD"]
```

---

## 3. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
    participant Caller as Cliente / Controlador
    participant Exporter as CanonicalMusicXmlExporter
    participant Partitioner as Particion Metrica y Ties
    participant AccEngine as Maquina de Alteraciones
    participant XSD as Esquema MusicXML 4.0 XSD

    Caller->>Exporter: exportFullSongScore(fullSong) / exportScore(score)
    Exporter->>Exporter: Emitir <work>, <identification>, <part-list> (<score-instrument>, <midi-instrument>)
    loop Para cada Part
        Exporter->>Partitioner: Particionar notas que cruzan compas o duracion irregular
        Partitioner-->>Exporter: Segmentos con tieStart / tieStop y tuplet ratios
        loop Para cada Measure
            Exporter->>Exporter: Emitir <attributes> (divisions, key, time, staves, clef, transpose)
            Exporter->>Exporter: Emitir <direction> (<direction-type> + <sound>) y <harmony>
            Exporter->>AccEngine: Calcular <accidental> por (staff, step, octave) en orden cronologico
            AccEngine-->>Exporter: Mapa de alteraciones explicitas (incluyendo natural)
            Exporter->>Exporter: Emitir flujos (staff, voice) con <backup>, <forward>, <chord/> y <note> en orden XSD
        end
    end
    Exporter-->>Caller: String XML MusicXML 4.0
    Caller->>XSD: xmllint --schema / MusicXmlXsdOfflineValidator
    XSD-->>Caller: Validacion exitosa (0 errores)
```

---

## 4. Precondiciones, Flujo Principal y Excepciones

### 4.1 Precondiciones
- La partitura de entrada (`HierarchicalScore`, `SongPackage` o `FullSongScore`) contiene al menos un compas o lista de partes validas en memoria.
- Las alturas de notas son parseables mediante `CanonicalPitchNotationCodec` o `SpelledPitch`.

### 4.2 Flujo Principal
1. El invocador llama a `exportToMusicXml`, `exportScore` o `exportFullSongScore`.
2. El exportador genera la cabecera XML UTF-8, `DOCTYPE` MusicXML 4.0 y el nodo raiz `<score-partwise version="4.0">`.
3. Se emiten `<work>`, `<identification>` y `<part-list>` declarando cada parte con `<score-instrument>` y `<midi-instrument>` (identificadores `xs:ID` y referencias `xs:IDREF` validas).
4. Para cada `<part>`, se particionan las notas que exceden la capacidad del compas o poseen duracion compuesta en cadenas ligadas (`tie start`/`stop` y `<tied>` en `<notations>`).
5. Por cada compas se emiten `<attributes>` iniciales o cambios de armadura/metrica, `<direction>` con `<direction-type>` obligatorio antes de `<sound>`, y `<harmony>` desde `ChordTrack`.
6. Se calcula el estado de alteraciones en orden cronologico reiniciando por compas segun la armadura, emitiendo `<accidental>natural</accidental>` ante cancelaciones.
7. Se serializan los flujos `(staff, voice)` usando `<backup>` y `<forward>` estrictamente positivos, `<chord/>` para notas simultaneas y todos los subelementos de `<note>` en secuencia XSD 4.0.
8. Se retorna la cadena XML valida contra `musicxml_4_0.xsd`.

### 4.3 Flujos Alternativos y de Error
- **Compas sin notas:** Se emite un silencio de duracion completa del compas para mantener validez XSD.
- **`FullSongScore` con lista de partes vacia:** Se genera una parte por defecto `P1` en `<part-list>` y `<part>`.
- **Identificador de parte con caracteres invalidos para `xs:ID`:** Se normaliza de forma determinista con prefijo alfabetico garantizando unicidad.
- **Notas de gracia (`grace == true`):** Se emite `<grace/>` omitiendo `<duration>` conforme a la eleccion del esquema XSD 4.0.
