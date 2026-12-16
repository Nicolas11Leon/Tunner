# DOC-QA01-2026-038: Cobertura de `StudentProfileSession`

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-038`
- **Título Oficial:** Cobertura de la sesión de perfiles de estudiante
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor del proyecto

## 1. Resumen Ejecutivo

Esta tranche QA-01 agrega pruebas de comportamiento para `StudentProfileSession`, que carga, selecciona, crea y persiste perfiles de progreso pedagógico en dispositivos compartidos. LCOV post-merge #1562 deja 59 de 94 líneas sin ejecutar (37,2% cubierto) en este controlador; no existe una suite directa.

La cobertura se añadirá mediante un almacén en memoria y un `TunerVmContext` controlado. Se verifican restauración de progreso, migración de motivación antigua, serialización de escrituras, límites y fallos de lectura/guardado. No se planean cambios de producción.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

La sesión coordina progreso del estudiante, reportes de práctica, repasos espaciados, estados de tareas, lecciones completadas y motivación. La falta de pruebas directas deja sin validar el aislamiento al cambiar de perfil y el comportamiento ante errores del almacén.

### 2.2 Fundamento Teórico / Físico / Musical

No se introducen algoritmos acústicos ni cálculos musicales. El alcance es la consistencia del estado pedagógico serializado.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Una biblioteca vacía crea el perfil principal por defecto y notifica el cambio.
- **REQ-02:** Una biblioteca existente restaura estilo de aprendizaje, reportes, repasos, tareas, lecciones y motivación del perfil activo.
- **REQ-03:** Seleccionar otro perfil persiste el estado actual antes de aplicar el destino y solicita auto-guardado.
- **REQ-04:** Crear perfiles valida nombre, disponibilidad de biblioteca y máximo de 32 estudiantes.
- **REQ-05:** Los errores de lectura y guardado quedan expuestos sin dejar el estado de importación o escritura inconsistente.
- **REQ-06:** Progreso legado sin ledger de motivación reconstruye sesiones desde reportes con notas.

### 3.2 Casos de Borde y Condiciones de Error

- Almacén vacío, error al cargar, perfil activo ausente, error al guardar, escrituras consecutivas, nombre vacío o mayor a 80 caracteres, biblioteca con 32 perfiles y selección del perfil activo.
- Un cambio de perfil cuyo guardado falla debe abortar la selección y propagar el error.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se reutilizan `StudentLibrary`, `StudentProfile`, `StudentProgress`, `LearnerProfileEntity` e `IStudentProfileStore` sin cambios.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Un fake de `IStudentProfileStore` conserva bibliotecas en memoria y puede fallar o demorar escrituras para observar orden y recuperación.

### 4.3 Capa de Presentación (Presentation Layer)

La suite ejercita `StudentProfileSession` con un `TunerVmContext` controlado y verifica efectos sobre el estado público, callbacks y notificaciones.

## 5. Criterios de Rendimiento y Benchmarking

- No se modifica producción ni el procesamiento de audio en tiempo real.
- Tests deterministas sin hardware, red ni temporizadores de sondeo; suite inferior a 700 LOC.

## 6. Plan de Pruebas y Validación (QA)

- [x] Cubrir carga inicial/existente, persistencia y selección/creación.
- [x] Cubrir límites y errores del almacén con aserciones de estado posterior.
- [x] Suite focal 13/13; LCOV local 94/94; regresión existente 2/2; analyzer limpio; test 332 LOC (<700).
- [x] CI #1563 y secret scan #588 verdes; LCOV oficial: sesión 94/94 (+59) y combinado 74.066/82.886 (+61 netas, 89,3589%).
- [ ] Confirmar CI post-merge; integrar en `qa` solo con checks verdes.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/tuner/presentation/controllers/student_profile_session.dart`
2. `lib/features/pedagogy_profiles/domain/student_profile.dart`
3. `lib/features/pedagogy_profiles/domain/i_student_profile_store.dart`
4. LCOV post-merge CI #1562: `student_profile_session.dart` 35/94; combinado `core/` + `features/` 74.005/82.886 (89,2853%).
5. LCOV oficial del PR #1039: `student_profile_session.dart` 94/94; combinado `core/` + `features/` 74.066/82.886 (89,3589%).
