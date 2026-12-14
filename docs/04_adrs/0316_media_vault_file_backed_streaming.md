# ADR-0316: Persistencia file-backed y preescucha streaming en Media Vault

- **Estado:** Aceptado
- **Fecha:** 2026-12-14
- **Contexto:** La importación actual materializa audio completo en bytes y PCM, y el preview reconstruye un WAV entero. DSP-13A ya proporciona decoder nativo file-backed con memoria de streaming acotada.
- **Decisión:** Copiar archivos seleccionados mediante stream a una ubicación del workspace confinada, guardar solo ruta relativa y metadata versionada, y reproducir con la capacidad explícita `IStudioFileStreamingAudioChannel` conectada al ring SPSC de DSP-13A. El `loadSource(filePath:)` genérico lee bytes completos, por lo que se excluye de este camino. Mantener importación legacy por bytes para activos embebidos o sin ruta y generar waveform y metadata por ventanas acotadas. El codec JSON versionado del catálogo permanece en `domain/`: convierte entidades puras y no puede crear una dependencia de `presentation/` hacia `data/`.
- **Consecuencias positivas:** Catálogo pequeño, recuperación offline tras reinicio, memoria temporal de importación acotada por chunk/ventana y reuso de contratos de streaming existentes.
- **Consecuencias negativas:** Los activos file-backed requieren que el archivo persistido exista; la pérdida de ese archivo impide preview. Mixdown arbitrario aún puede necesitar una ruta de procesamiento acotado posterior.
- **Alternativas consideradas:** conservar bytes+PCM (mantiene el problema de memoria); retener solo el path original (no portable ni confiable ante borrado/movido); decodificar todo a PCM al restaurar (incompatible con memoria acotada).
- **Compatibilidad:** leer el catálogo legacy sin versión explícita; emitir versión nueva al persistir y conservar `rawBytesBase64` solo para el camino legacy.
