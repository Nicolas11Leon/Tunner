# Plan de cobertura de progreso y perfiles

- ID: PLAN-GLOBAL-QA-2026-0132
- Fase: Global
- Estado: En Progreso
- ADR: N/A
- Documento base: [Especificación](../03_technical_specifications/DOC_QA01_PROGRESS_PROFILE_COVERAGE.md)

## 1. Alcance y objetivos
Contribuir a #810 con pruebas de los dos diálogos. Se excluyen cambios a producción.

## 2. Dependencias y tecnologías
Flutter y Dart del proyecto, con flutter_test. No se introducen dependencias ni trabajo en el hilo de audio.

## 3. Ejecución
1. Preparar registros de progreso y perfiles.
2. Sustituir operaciones asíncronas por dobles.
3. Validar límites, selección y errores.
4. Ejecutar análisis y pruebas con cobertura.

## 4. Rollback
Revertir el commit de esta iteración.

## 5. Aceptación
- [ ] Pruebas y análisis correctos.
- [ ] CI verifica cobertura y regresiones.
- [ ] Integración a QA según autorización del creador.
