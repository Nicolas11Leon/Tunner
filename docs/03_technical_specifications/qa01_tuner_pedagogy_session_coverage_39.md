# DOC-QA01-2026-039: Cobertura de `TunerPedagogySessionController`

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-039`
- **Título Oficial:** Cobertura del controlador de sesión pedagógica del afinador
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor del proyecto

## 1. Resumen Ejecutivo

Esta tranche QA-01 añade pruebas directas al controlador que conecta preferencias de aprendizaje, tareas guiadas, repetición espaciada, conversión de tomas y herramientas de práctica vocal. El LCOV oficial de CI #1564 cubre 150/205 líneas; no existe una suite directa del controlador.

Los tests usarán un `TunerVmContext` y payloads controlados para comprobar las transiciones observables y los errores de carga/evaluación. Se mantiene la producción intacta y no se invoca hardware de audio.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El controlador actualiza perfil activo y contadores, coordina tareas pedagógicas, persiste respuestas Ebbinghaus y convierte tomas soltadas en resultados de Auto-Tune o reportes de práctica. La cobertura indirecta deja sin verificar ramas de validación y recuperación del flujo de sesión.

### 2.2 Fundamento Teórico / Físico / Musical

No se añaden algoritmos ni constantes DSP. Las pruebas verifican coordinación de modelos y límites de la capa pedagógica existente.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Cambiar o actualizar perfil sincroniza Smart Wait, reinicia contadores consecutivos, solicita guardado y notifica.
- **REQ-02:** Iniciar tareas registra el estado y activa modo de práctica rítmica o adaptación instrumental según dominio.
- **REQ-03:** Completar una lección es idempotente y marca como completa la tarea activa.
- **REQ-04:** Una respuesta de entrenamiento auditivo solo cambia el motor Ebbinghaus si el intervalo está registrado.
- **REQ-05:** Un preset de Auto-Tune limita la referencia a 415–466 Hz y activa el modo; payloads de audio no resolubles devuelven un fallo.
- **REQ-06:** El evaluador de práctica reutiliza tomas existentes o agrega una toma de fallback y publica un reporte observable.
- **REQ-07:** Los cambios de Minus-One aplican solo cuando el servicio devuelve un mezclador actualizado.

### 3.2 Casos de Borde y Condiciones de Error

- Perfiles custom/adulto/conservatorio; tarea rítmica sin pasos y tarea melódica con pasos.
- Respuesta auditiva para intervalo ausente o presente, con tiempo de respuesta fuera del rango normal.
- Preset sin referencia, referencia fuera de límites y Auto-Tune ya activo.
- Payload de toma existente, vacío o con bytes WAV inválidos; evaluación sin muestras con voz.
- Biblioteca activa sin pista seleccionable, y volúmenes Minus-One inválidos o sin cambios.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se reutilizan `LearnerProfileEntity`, `PedagogicalTaskEntity`, `MusicalInterval`, `PracticeTakeEntity` y `PracticeReportEntity`; no se modifican contratos.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Los tests usan servicios no-op/in-memory ya ofrecidos por `TunerVmContext`, sin micrófono, disco ni FFI.

### 4.3 Capa de Presentación (Presentation Layer)

Se inspeccionan efectos del controlador mediante el contexto, el reporte agregado, el estado del recorder y callbacks de notificación/autoguardado.

## 5. Criterios de Rendimiento y Benchmarking

- No se modifica producción ni la ruta de audio en tiempo real.
- No se crean bucles de espera; el test file debe quedar bajo 700 LOC.

## 6. Plan de Pruebas y Validación (QA)

- [x] Cubrir perfil, tareas, respuestas auditivas, drops Auto-Tune/evaluador, Minus-One y conversión de partitura.
- [x] Suite focal: 9/9; regresión Ebbinghaus: 2/2; LCOV aislado del controlador: 127/205 (no representa el delta consolidado).
- [x] Analyzer focal limpio, formato aplicado, `git diff --check` limpio y suite bajo 700 LOC (203 líneas).
- [ ] Revisar CI post-merge, secret scan y LCOV oficial antes de integrar esta tranche en `qa`.
- [ ] Revisar CI, secret scan y LCOV oficial antes de integrar en `qa`.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/tuner/presentation/controllers/tuner_pedagogy_session_controller.dart`
2. `lib/features/tuner/presentation/controllers/tuner_vm_context.dart`
3. `lib/features/vocal_autotune/presentation/vocal_pedagogy_controller.dart`
4. LCOV oficial de CI #1564: `tuner_pedagogy_session_controller.dart` 150/205; combinado `core/` + `features/` 74.066/82.886 (89,3589%).
5. Verificación local de esta tranche: suite focal aislada cubre 127/205 líneas; el LCOV oficial del PR determinará el delta real sobre la suite completa.
