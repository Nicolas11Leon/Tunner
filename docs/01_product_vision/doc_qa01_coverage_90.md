# DOC-QA-2026-01 — Cobertura de regresión
- Estado: Review
- Fecha de creación y modificación: 2026-12-15
- Fase: Global
- Autor: Mantenedor de Tunner

## 1. Resumen
Elevar la cobertura de líneas mediante pruebas de comportamiento en rutas críticas.

## 2. Contexto
El informe de QA de #971 contiene líneas sin ejecutar. La cobertura se calcula como líneas cubiertas divididas por líneas instrumentadas.

## 3. Especificación
Medir el informe combinado de los shards y alcanzar 90% global. Probar casos normales, límites y errores sin alterar la lógica de producción.

## 4. Arquitectura
Pruebas de dominio y widgets con dobles de los puertos existentes; se conserva el esquema LCOV de CI.

## 5. Rendimiento
Las pruebas no requieren dispositivos ni servicios externos.

## 6. Validación
Comparar el LCOV combinado con el umbral de 90%; ejecutar análisis y pruebas de arquitectura.

## 7. Referencias
CI Tunner y script scripts/check_coverage_threshold.dart.
