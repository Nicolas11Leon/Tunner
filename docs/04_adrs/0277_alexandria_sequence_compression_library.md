# ADR 0225: Biblioteca de Alejandria Musical y Codec Hibrido por Sucesiones Matematicas

- **Estado:** Aceptado
- **Fecha:** 2026-12-02
- **Autores:** Tunner Core Engineering
- **Relacionado con:** `UC-111`, `UC-110`, `ADR 0224`

---

## 1. Contexto

El creador requiere almacenar una biblioteca amplia de canciones y riffs multi-instrumento ("Biblioteca de Alejandría") en Tunner ocupando el mínimo espacio posible sin degradar la calidad sonora ni la fidelidad de las partituras.

---

## 2. Decision

1. **Separar la representacion en dos capas complementarias (`SequenceLosslessCodec`):**
   - **Capa Simbolica (`.tunner.seq`):** Comprime secuencias de acordes, grooves y compases `MeasureEntity` mediante deduplicación de motivos, codificación RLE + transposición entera y `zlib`. Permite reconstruir pistas de Guitarra, Piano, Bajo y Batería con 0 pérdida simbólica y síntesis determinista local.
   - **Capa PCM Lossless (`LinearSequencePcmCodec`):** Para audio real `Int16List`, selecciona automáticamente el orden de diferencias finitas $k \in \{0, 1, 2, 3\}$ que minimiza la suma de residuos absolutos (L1), codifica los residuos con ZigZag + Varint + `zlib` y garantiza reconstrucción bit a bit exacta.
2. **Carpeta global en el repositorio:** `assets/alexandria_library/` con manifiesto e índices de canciones comprimidas listas para uso inmediato y extracción rápida de riffs.
3. **Modulo MCP dedicado (`AlexandriaLibraryMcpModule`):** Registrado en `TunnerMcpBootstrap` (`expectedModuleCount = 22`).

---

## 3. Consecuencias

- **Positivas:** Supera en 100x–1000x el tamaño de archivos WAV para repertorio simbólico multi-instrumento manteniendo calidad de estudio al sintetizar al vuelo, y ofrece compresión verdaderamente lossless bit-a-bit para audio PCM real sin dependencias nativas.
- **Negativas / Trade-offs:** La reconstrucción sonora de canciones simbólicas depende del determinismo de los motores locales de Tunner; si se requiere audio grabado irreproducible (ej. voz humana), se emplea la capa PCM lossless.
