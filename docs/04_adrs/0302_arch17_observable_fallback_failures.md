# ADR-0302: registrar errores antes de conservar fallbacks operativos

- **Estado:** Aceptado
- **Contexto:** importación, persistencia local y reproducción DJ contienen capturas que continúan con un fallback, pero omiten la causa de fallos operativos. No todos los `catch` silenciosos son equivalentes: algunos protegen limpieza secundaria, detección opcional de plataforma o recuperación.
- **Decisión:** reutilizar `IStudioLogger` existente para los errores operativos absorbidos, registrando componente, operación, excepción y stack trace antes de ejecutar el fallback. Mantener los fallbacks offline y clasificar explícitamente los catches secundarios/de capacidad en la especificación. No introducir un `Result/Failure` global.
- **Consecuencias:** los fallos que antes eran invisibles quedan diagnosticables sin cambiar el resultado público de respaldo. El logger es opcional en `DjDeckAudioService` para preservar compatibilidad.
- **Alternativas consideradas:** propagar todas las excepciones, lo que elimina fallbacks offline válidos; reemplazar servicios por un contrato global, lo que amplía el cambio y afecta APIs independientes.
