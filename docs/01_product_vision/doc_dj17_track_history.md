# DOC-DJ-2026-17 — Historial de sesiones DJ
- Estado: Review
- Fecha de creación: 2026-12-15
- Última modificación: 2026-12-15
- Fase: Global
- Autor / revisor: Mantenedor de Tunner

## 1. Resumen
Registrar las pistas reproducidas durante una sesión DJ y permitir exportar el historial en TXT o M3U.

## 2. Contexto
El estado de los decks conserva solo la pista cargada. El historial ordena los inicios de reproducción por tiempo de sesión. No interviene en el procesamiento de muestras.

## 3. Especificación
- REQ-01: Registrar una entrada al iniciar una pista cargada; reanudarla no duplica la entrada.
- REQ-02: Conservar deck, título, artista, ruta disponible y hora de inicio.
- REQ-03: Exportar TXT con todas las entradas y M3U con rutas disponibles y metadatos.
- REQ-04: Informar errores de escritura y sesiones vacías.

### Casos límite
Las pistas sin ruta aparecen en TXT y se omiten de M3U para evitar referencias inválidas. Cargar otra pista habilita un nuevo registro.

## 4. Diseño
El dominio mantiene un historial de sesión asociado al orquestador. La infraestructura existente del workspace escribe los bytes UTF-8. La presentación muestra entradas y solicita exportación.

## 5. Rendimiento
No se ejecuta trabajo en el callback de audio. El historial conserva hasta 1000 inicios recientes para limitar memoria.

## 6. Validación
Pruebas de orden, pausa, recarga, hot cues, exportación y errores de escritura.

## 7. Referencias
Caso de uso 845; contrato StudioFileSystemRepository.
