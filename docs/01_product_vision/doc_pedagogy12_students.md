# DOC-PEDAGOGY-2026-12 — Perfiles de estudiantes
- Estado: Review
- Fecha de creación y modificación: 2026-12-15
- Fase: Fase 3
- Autor: Mantenedor de Tunner

## 1. Resumen ejecutivo
Permitir que varios estudiantes compartan el equipo conservando su progreso individual.

## 2. Contexto y fundamento
La configuración pedagógica actual representa un tipo de aprendizaje. La identidad del estudiante debe ser independiente de ese tipo.

## 3. Especificación
REQ-01: crear y seleccionar estudiantes locales.
REQ-02: conservar informes de práctica, revisión auditiva y tareas por estudiante.
REQ-03: recuperar los datos existentes como perfil inicial.
Los datos corruptos se rechazan sin sobrescribir la biblioteca.

## 4. Arquitectura
Dominio: identidad y progreso serializables. Datos: biblioteca local mediante el puerto de archivos. Presentación: selector y coordinación del estado activo.

## 5. Rendimiento
La biblioteca se guarda fuera del procesamiento de audio y limita su tamaño.

## 6. Validación
Pruebas de aislamiento, migración, persistencia y selección; análisis y CI.

## 7. Referencias
ADR 0356 y UC-848.
