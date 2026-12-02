# ADR 0215: Biblioteca Eager de Partituras Pregrabadas con Beats de Bajo y Sincronizacion a Consola DJ

## Estado
Aprobado (Approved) - 2026-11-30

## Contexto
Los usuarios necesitan patrones ritmicos reales de bajo (en Clave de Fa) y acompañamiento por genero musical listos tanto para lectura/practica en partitura como para mezcla directa en la Consola DJ de Tunner, sin reconstruccion perezosa en tiempo de ejecucion.

## Decisión
1. **Catalogo Precomputado Eager (`SongDecomposerService.getPrerecordedRhythmBassLibrary()`):**
   - Precomputar estaticamente 7 obras ritmicas con teoria musical autentica: *Rock / Pop 8th Bass*, *Salsa Tumbao Sincopado*, *Bossa Nova Bass Groove*, *Reggaeton / Dembow Bass*, *Jazz Walking Bass*, *Funk Slap 16th Groove* y *Vals Clasico 3/4 Bass*.
   - Cada `SongPackage` incluye su particella de bajo (`electricBass` / `cello` en Clave de Fa) y reduccion de piano (`grandPiano` en Grand Staff), garantizando `isValidScore == true`.
2. **Exposicion Dual en UI:**
   - Mostrar la seccion **Partituras Pregrabadas** dentro de `SongDecomposerModal` (pestaña de plantillas/pregrabadas) para carga inmediata al estudio.
   - Mostrar la misma seccion **Partituras Pregrabadas (Beats de Bajo)** dentro de `DjTrackLoaderModal` (pestaña Repertorio) para enviar cualquier ritmo o su bajo aislado directamente a Deck A o Deck B.

## Consecuencias
### Positivas
- Reutilizacion unificada de `SongPackage`, `InstrumentPartEntity` y `DjConsoleViewModel.loadSongPartToDeck`.
- Acceso en $O(1)$ sin *lazy computation*.
### Negativas / Mitigaciones
- Incremento minimo de memoria estatica para los 7 paquetes de 2 compases, acotado y determinista.
