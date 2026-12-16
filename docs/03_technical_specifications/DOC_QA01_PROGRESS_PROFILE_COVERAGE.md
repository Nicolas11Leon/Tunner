# Validación de progreso y perfiles

- ID: DOC-QA-2026-0132
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor: Mantenimiento Tunner

## 1. Resumen ejecutivo
Se prueban las interacciones de progreso de práctica y gestión de estudiantes mediante dobles de presentación.

## 2. Contexto y fundamento
Los modales tienen cobertura parcial o nula en CI. La meta semanal está limitada a 1–21 sesiones; el registro calcula sesiones y rachas por día local.

## 3. Especificación funcional
- REQ-01: mostrar progreso y ajustar la meta dentro de sus límites.
- REQ-02: mostrar errores de carga y escritura.
- REQ-03: crear y seleccionar estudiantes, mostrando errores de validación.

## 4. Diseño técnico
Se conservan los contratos de dominio y persistencia. Los dobles sustituyen las operaciones del ViewModel y de la sesión en las pruebas de widgets.

## 5. Rendimiento
Las pruebas no alteran los bucles de audio ni la persistencia real.

## 6. Validación
- [ ] Pruebas de widgets y análisis.
- [ ] Comparar líneas ejecutadas con CI.

## 7. Referencias
- [Plan](../05_implementation_plans/PLAN_QA01_PROGRESS_PROFILE_COVERAGE.md)
- PracticeMotivationLedger y StudentProfileSession.
