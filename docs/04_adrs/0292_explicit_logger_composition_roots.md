# ADR-0292: Inyección explícita de logger en los composition roots

## Estado

Aceptado

## Contexto

`StudioCompositionRoot` y `HeadlessCompositionRoot` ensamblan dependencias explícitas, pero todavía referenciaban `StudioDebugLogger.instance` y `StudioStderrLogger.instance` en sus implementaciones. Esto ocultaba una dependencia compartida y dificultaba aislar el grafo, aunque el resto de servicios se creara desde cada root.

## Decisión

Cada composition root recibe un `IStudioLogger` por su API de creación y lo conserva como propiedad del grafo. Ambos ofrecen una implementación predeterminada nueva y sin estado compartido en su frontera pública. Todos los servicios, gateways y view models creados por el root usan esa misma referencia. Los roots no consultan singletons de logger durante el ensamblaje.

## Consecuencias

- Los tests pueden proporcionar un logger aislado y verificar la propagación al grafo.
- El logger queda visible como una dependencia propiedad del composition root.
- Los llamadores de `HeadlessCompositionRoot` deben decidir explícitamente el logger.
- No cambia el formato, destino ni semántica de los mensajes registrados.
