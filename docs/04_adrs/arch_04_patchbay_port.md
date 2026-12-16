# ADR: puerto de audio para el patchbay

- **Estado:** Aceptado
- **Contexto:** `StudioPatchbayRoutingService` requiere enviar comandos de audio, pero el dominio no debe depender del motor FFI ni de la matriz de infraestructura.
- **Decisión:** `IPatchbayAudioSink` en `core/channels/domain` define el contrato de comandos. La composición inyecta el adaptador concreto fuera del dominio.
- **Consecuencias:** El dominio queda aislado y puede probarse con un doble o ejecutarse sin audio. No se introduce procesamiento ni dependencia adicional en el callback.
