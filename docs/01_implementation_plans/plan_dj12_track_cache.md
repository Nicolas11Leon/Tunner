# Plan DJ-12
- **ID del Plan:** PLAN-F2-DJ-2026-680
- **Título de la Implementación:** Caché local de análisis de pistas
- **Fase del Proyecto:** Fase 2
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0332](../04_adrs/0332_dj_track_cache.md)
- **Documento Funcional Base:** [DJ-12](../03_technical_specifications/dj12_track_cache.md)

## 1. Alcance y objetivos
Reutilizar BPM, origen, clave y resumen de forma de onda de archivos locales. Conservar los cues mediante el almacén local existente. Invalidar el análisis si cambian tamaño o fecha de modificación.

## 2. Dependencias
Dart, Flutter y motor C existentes. La lectura de muestras para clave usa un número fijo de ventanas fuera del hilo de audio.

## 3. Ejecución
1. [x] Definir registro versionado y contrato de caché.
2. [x] Obtener clave de ventanas acotadas y guardar el análisis local.
3. [x] Restaurar el análisis y guardar cambios de cuadrícula.
4. [x] Verificar invalidación, concurrencia, análisis y CI.

## 4. Rollback
Revertir la PR. La caché es independiente de los archivos de audio y de los cues existentes.

## 5. Aceptación
- [x] Reabrir un archivo válido evita el análisis.
- [x] Los cambios manuales de cuadrícula sobreviven a la reapertura.
- [x] Los archivos modificados invalidan el registro.
- [ ] CI aprobada.
