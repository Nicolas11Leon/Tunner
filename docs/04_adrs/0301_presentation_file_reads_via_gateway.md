# ADR-0301: leer archivos de usuario desde presentación mediante gateways

- **Estado:** Aceptado
- **Contexto:** `DjVmTrackLoaderController`, `DjDeckPayloadLoader` e `InstrumentSoundFontSelectorModal` abren `File` desde presentación, acoplándose a `dart:io` y a rutas locales concretas.
- **Decisión:** reutilizar `IStudioFileBytesReader` sobre el gateway de archivos inyectado. Conservar `StudioFileSystemRepository` para archivos relativos del workspace. No añadir puertos ni mover lógica de audio a infraestructura.
- **Consecuencias:** presentación queda agnóstica de filesystem; los adaptadores siguen siendo dueños de `dart:io`. Las plataformas sin capacidad de lectura deben devolver ausencia y usar el fallback/error definido por cada flujo.
- **Alternativas consideradas:** conservar el acceso directo, que rompe Clean Architecture y no es portable; introducir otro lector de archivos, que duplicaría la capacidad existente.
