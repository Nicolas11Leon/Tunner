# Plan de cobertura de práctica armónica

- ID: PLAN-GLOBAL-QA-2026-0130
- Fase: Global
- Estado: En Progreso
- ADR: N/A
- Documento base: [Especificación](../03_technical_specifications/DOC_QA01_HARMONIC_PRACTICE_COVERAGE.md)

## 1. Alcance y objetivos
Cubrir la interfaz de práctica armónica para contribuir a #810. Se incluyen pruebas de widgets y documentación; se excluyen cambios al audio y al catálogo.

## 2. Dependencias y tecnologías
Flutter y Dart fijados por el proyecto; se utiliza flutter_test. Sin dependencias nuevas ni impacto en el bucle de audio.

## 3. Ejecución
1. Mantener los contratos de dominio.
2. Sustituir el audio por un doble en las pruebas.
3. Ejercitar reproducción, selección y cierre.
4. Ejecutar análisis y pruebas con cobertura.

## 4. Rollback
Revertir el commit de esta iteración; la base se identifica en el historial de la rama.

## 5. Criterios de aceptación
- [ ] Pruebas y análisis correctos.
- [ ] CI verifica la cobertura y no introduce regresiones.
- [ ] Revisión del creador mediante el flujo de integración a QA autorizado.
