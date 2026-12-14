# PLAN-PERF-STREAM-2026-005

- **Título de la Implementación:** Evitar despacho broadcast sin consumidores activos
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0300](../04_adrs/0300_broadcast_stream_listener_gating.md)
- **Documento Funcional Base:** [UC-276](../02_use_cases/276_uc_perf_us_5_3_stream_gating.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Reducir trabajo de asignación, cálculo y despacho en productores broadcast de alta frecuencia cuando ningún suscriptor consume sus eventos, manteniendo los relojes, captura y datos de audio necesarios.

### 1.2 Límites del Alcance

- **Incluido:** captura PCM de entrada, vúmetro/streams de amplitud y transporte, duración de captura, `SignalBus.emit` y pruebas focalizadas.
- **Excluido:** cambiar cadencias de audio, detener relojes/captura, migrar streams de baja frecuencia o rediseñar el ring buffer nativo.

## 2. Análisis de Dependencias y Tecnologías

- Dart/Flutter y `StreamController.broadcast` existentes; sin dependencias nuevas ni ABI/FFI.
- No se cambia el grafo de audio ni el formato de los eventos. Los productores comprueban `hasListener` antes de crear/empujar eventos no observados.

## 3. Plan Paso a Paso de Ejecución

1. [x] Inventariar productores actuales y comprobar cuáles ya están protegidos.
2. [x] Corregir el alcance del ticket: hay 23 controladores broadcast, no 46; el drenaje maestro corre en infraestructura y es necesario durante grabación.
3. [ ] Aplicar gating a rutas de alta frecuencia y evitar copias/escalado en destinos SignalBus sin listeners.
4. [ ] Añadir pruebas de ausencia/presencia de listeners y de reproducción/captura activa.
5. [ ] Ejecutar análisis, pruebas focalizadas, límite LOC y CI completo.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** commit base `ee741382093e07cfdd7a2906eb47e38a20f501fb` (`qa`).
- **Mitigación Inmediata:** revertir el commit de gating; las publicaciones previas permanecen en su cadencia normal.

## 5. Criterios de Aceptación

- [ ] Los streams seleccionados no emiten ni crean eventos sin listeners.
- [ ] La captura, el reloj de transporte y el drenaje del tap maestro siguen funcionando con la UI desmontada.
- [ ] SignalBus conserva eventos para destinos escuchados y evita escalar payloads descartados.
- [ ] Pruebas, análisis, límites de LOC y CI pasan.
- [ ] ADR, especificación y UC actualizados.
