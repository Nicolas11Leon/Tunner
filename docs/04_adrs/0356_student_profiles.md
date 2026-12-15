# ADR 0356 — Identidad y progreso de estudiantes
## Estado
Aceptado
## Contexto
Los informes y revisiones se guardan como un único historial de usuario.
## Decisión
Persistir una biblioteca local de perfiles con instantáneas de progreso. Migrar el estado anterior al primer perfil y guardar antes de cambiar de identidad.
## Consecuencias
El equipo comparte preferencias de hardware y mantiene separados los datos pedagógicos. Las escrituras deben serializarse.
