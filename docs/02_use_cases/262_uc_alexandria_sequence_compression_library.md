# Caso de Uso 111: Biblioteca de Alejandria Musical y Codec Hibrido por Sucesiones Matematicas

**ID:** `UC-111-ALEXANDRIA-SEQUENCE-COMPRESSION`  
**Estado:** Aprobado  
**Fecha:** 2026-12-02  
**Modulo:** `lib/features/song_library/`, `assets/alexandria_library/`, `lib/mcp/modules/`

---

## 1. Resumen Ejecutivo y Fundamento Teorico

Por el Teorema de Codificacion de Fuente de Shannon, ningun algoritmo sin perdida puede comprimir arbitrariamente audio PCM crudo mas alla de su entropia estadistica. Para superar el limite practico de almacenamiento (donde un WAV estereo/mono de 3 minutos pesa 15-30 MB) sin perder calidad musical, Tunner implementa una arquitectura **hibrida de dos capas** para su **Biblioteca de Alejandria**:

1. **Capa Simbolica por Sucesiones Motivicas (`SymbolicSequenceCodec`):**  
   Almacena pistas multi-instrumento (Guitarra, Piano, Bajo, Bateria) mediante deteccion de motivos canonicos, reglas de repeticion (RLE), transposiciones por intervalos enteros y delta-ticks comprimidos con ZLib (`FlateDecode`). La reconstruccion de partituras `MeasureEntity` es **100% sin perdida**, y el audio se regenera al vuelo con los motores deterministicos de Tunner (`GuitarStudioEngine`, `PianoStudioEngine`, `BassStudioEngine`, `DrumsStudioEngine`), logrando ratios de **100x a 1000x** respecto al WAV equivalente.
2. **Capa PCM Lossless por Prediccion Lineal / Diferencias Finitas (`LinearSequencePcmCodec`):**  
   Para grabaciones o stems de audio PCM16 real, evalua predictores por diferencias finitas de Newton de orden $k \in \{0, 1, 2, 3\}$ ($\Delta^1, \Delta^2, \Delta^3$), codifica el residuo con ZigZag + Varint + ZLib y reconstruye exactamente cada muestra `Int16` sin perdida bit a bit (`decoded[i] == original[i]`).

---

## 2. Diagrama de Casos de Uso

```mermaid
flowchart LR
  User["Musico / Productor"]
  Agent["Agente IA (MCP)"]

  subgraph Alexandria["Biblioteca de Alejandria (Offline)"]
    UC1["Explorar catalogo y sacar pistas/riffs rapidos"]
    UC2["Comprimir cancion simbolica por sucesiones"]
    UC3["Comprimir audio PCM16 lossless con diferencias finitas"]
    UC4["Descomprimir y verificar integridad bit-a-bit"]
  end

  User --> UC1
  User --> UC2
  User --> UC3
  UC2 --> UC4
  UC3 --> UC4
  Agent --> UC1
  Agent --> UC2
  Agent --> UC3
```

---

## 3. Diagrama de Secuencia (Compresion Hibrida y Reconstruccion)

```mermaid
sequenceDiagram
  participant Caller as UI / CLI / MCP
  participant Codec as SequenceLosslessCodec
  participant Engines as StudioEngines (Guitar/Piano/Bass/Drums)

  Caller->>Codec: encodeSymbolicSong(song) / encodePcm16(samples)
  Codec->>Codec: Deduplica motivos + delta/RLE o orden optimo Delta^k (0..3) + ZLib
  Codec-->>Caller: Paquete binario compacto (.tunner.seq) + ratio real
  Caller->>Codec: decodeSymbolicSong(bytes) / decodePcm16(bytes)
  Codec-->>Caller: MeasureEntity[] exacto o Int16List bit-a-bit identico
  Caller->>Engines: Sintetizar pista o riff rapido al vuelo
```

---

## 4. Precondiciones y Postcondiciones

- **Precondiciones:** Ejecucion 100% local en Pure Dart (`dart:io` `zlib`, `dart:typed_data`, `dart:convert`), sin dependencias externas ni red.
- **Postcondiciones:**
  1. Todo paquete simbolico descomprimido coincide exactamente con los compases `MeasureEntity` originales.
  2. Todo paquete PCM descomprimido cumple `decoded[i] == original[i]` para el 100% de las muestras.
