# Plan DSP-13B: Controles seguros de streaming nativo

## Metadatos del Plan

- **ID del Plan:** `PLAN-DSP-13B-2026-001`
- **Título de la Implementación:** Controles de seek, loop y formatos para el productor nativo
- **Fase del Proyecto:** Fase 2
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0313](../04_adrs/0313_dsp13b_generation_safe_stream_controls.md)
- **Documento Funcional Base:** [DSP-13B](../03_technical_specifications/dsp13b_stream_controls.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Extender el productor acotado de DSP-13A para decodificar FLAC y procesar seek/loop concurrentes sin exponer PCM de una generación anterior ni ejecutar trabajo bloqueante en el callback.

### 1.2 Límites del Alcance

- **Incluido:** controles nativos por pista, generación de reproducción, extensión del ring de archivo, FLAC/WAV, archivo inválido, EOF, cancelación y pruebas deterministas.
- **Excluido:** UI/FI de DJ (#902), red, time stretch, Media Vault y formatos que miniaudio no soporte en la configuración actual.

## 2. Análisis de Dependencias y Tecnologías

- C11 y el miniaudio ya vendorizado; no se agregan dependencias.
- El worker conserva la propiedad del decoder. Los controles cruzan hilos mediante atómicos; el callback solo aplica flush no bloqueante del ring.
- Riesgo principal: carreras entre seek y publicación; se mitiga con generación solicitada/publicada y barrera de publicación probada bajo render concurrente.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Contrato y documentación
- [x] Definir estados, generaciones y límites del API.
- [x] Registrar caso de uso, especificación y ADR.

### Paso 2: Infraestructura nativa
- [x] Añadir seek absoluto expresado en frames PCM de salida y toggle de loop atómico.
- [x] Aislar cada publicación por generación; descartar buffers anteriores tras seek.
- [x] Repetir desde el inicio en EOF solo si loop está habilitado.
- [x] Mantener decoder y memoria de staging exclusivamente en el worker.

### Paso 3: Pruebas, verificación y limpieza
- [x] Probar fixtures WAV/FLAC válidos, archivo inválido, seek, loop y stop determinísticamente.
- [x] Ejecutar guard realtime con fuente de archivo para alloc/free, mutex, archivo y espera.
- [ ] Ejecutar CI completa y resolver los fallos nuevos contra qa.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `cacb7925` (DSP-13A integrado en `qa`).
- **Mitigación:** revertir la extensión de controles; conservar DSP-13A con WAV, EOF y memoria acotada.

## 5. Criterios de Aceptación

- [ ] Ningún frame de una generación anterior se consume después de aplicar seek.
- [ ] Seek/loop no compiten por el decoder ni bloquean el callback.
- [ ] FLAC/WAV válidos reproducen y archivos corruptos/inválidos informan error.
- [ ] Render desde archivo mantiene cero I/O, malloc/free, mutex y espera.
- [ ] Tests nativos y CI verde; documentación refleja la cobertura y los límites reales.
