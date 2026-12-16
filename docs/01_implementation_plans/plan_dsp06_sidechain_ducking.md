# Plan de Implementación: DSP-06 Sidechain Ducking en el grafo C11

- **ID del Plan:** PLAN-F2-DSP06-2026-001
- **Título de la Implementación:** Ducking entre pistas con detector sidechain nativo
- **Fase del Proyecto:** Fase 2
- **Estado:** Aprobado / En Progreso
- **ADR Relacionado:** [ADR-0317](../04_adrs/0317_dsp06_sidechain_ducking.md)
- **Documento Funcional Base:** [Especificación DSP-06](../03_technical_specifications/dsp06_sidechain_ducking.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Permitir que una pista de clave module la ganancia de una pista objetivo en el mezclador C11 mediante compresión sidechain por muestra, con ataque y release suavizados, configuración por la cola de comandos existente y sin trabajo variable ni asignaciones dentro del callback.

### 1.2 Límites

- **Incluido:** enlace clave/objetivo, detector estéreo de pico, ley de compresión hard-knee, controles C/Dart FFI, prelectura acotada de bloques, pruebas de señal y guards de tiempo real.
- **Excluido:** UI de Patchbay, sidechain por banda/filtro, lookahead, compresión paralela, ducking sobre buses y nuevos paquetes.

## 2. Dependencias y tecnologías

- Reutilizar Dart FFI, la cola SPSC de comandos y los buffers fijos de `TunnerAudioEngine`.
- No se agrega dependencia ni se cambia la firma del comando POD existente.
- El buffer de cada pista se reserva dentro del estado del motor al crearlo: `2 * 16 pistas * 4096 frames * sizeof(float) = 524288 bytes` adicionales máximos. No se asigna memoria en el callback.
- El callback mantiene recorrido acotado por pistas y frames; el factor de trabajo sigue siendo `O(tracks * frames)`.

## 3. Plan paso a paso

### Paso 1: Dominio y contrato
- [x] Documentar rangos, defaults, condiciones inválidas y contrato de sidechain.
- [x] Extender el enum POD C y el espejo Dart con comandos para ruta, dinámica y tiempos.
- [x] Exponer controles sin acoplar dominio ni presentación a FFI.

### Paso 2: Infraestructura C11
- [x] Añadir buffers estéreo por pista para separar lectura/procesamiento de mezcla.
- [x] Procesar todas las fuentes antes de mezclar para permitir claves de cualquier índice.
- [x] Medir detector y calcular ganancia objetivo con envolvente exponencial ataque/release.
- [x] Aplicar ducking antes de distribuir la pista a sus buses y envíos.
- [x] Ignorar autorreferencia, índices inválidos y parámetros no finitos; la clave silenciosa libera la envolvente.

### Paso 3: Pruebas
- [x] Probar ducking, estéreo enlazado, release, clave posterior, autorreferencia e índices inválidos por C/FFI.
- [x] Ejecutar guards de asignaciones/bloqueos en callback y regresiones nativas/Dart de audio.

### Paso 4: Integración y documentación
- [x] Actualizar UC-292, especificación, ADR e índices.
- [ ] Ejecutar analyzer, pruebas Flutter y nativas, gate LOC y CI completa.
- [ ] Corregir cada fallo de CI antes del merge a `qa`.

## 4. Rollback

Revertir el PR. El nuevo efecto inicia deshabilitado y los proyectos existentes conservan la mezcla previa. Los comandos nuevos se eliminan sin migrar datos persistentes.

## 5. Criterios de aceptación

- [x] Ducking ajustable por ruta de sidechain, umbral, ratio, ataque y release.
- [x] Detector y ganancia operan por muestra sin I/O, locks ni asignaciones en el callback.
- [x] Claves con índice mayor que el objetivo funcionan.
- [x] Configuración inválida no cambia el estado activo.
- [ ] Pruebas nativas/Flutter, analyzer, realtime guards, ciclos Tarjan y CI pasan.
- [x] Ningún archivo fuente excede 700 LOC.
- [ ] PR a `qa` cierra #653.
