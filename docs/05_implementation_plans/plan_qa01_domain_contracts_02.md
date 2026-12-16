# PLAN-GLOBAL-QA-2026-02 — Cobertura de contratos de dominio

- Fase: Global
- Estado: Aprobado
- ADR: N/A
- Documento funcional: [Especificación](../03_technical_specifications/qa01_domain_contracts_02.md)

## 1. Alcance
Añadir pruebas deterministas de entidades y controladores existentes. La cobertura final se mide en CI.

## 2. Dependencias
Se utilizan Dart, Flutter y flutter_test existentes. Sin dependencias nativas nuevas.

## 3. Ejecución
1. Cubrir serialización y estados del catálogo.
2. Cubrir historial y selección de partituras.
3. Cubrir retención y límites musicales.
4. Ejecutar pruebas y análisis; revisar cobertura.

## 4. Rollback
Revertir el commit de pruebas sobre ae9f6c50.

## 5. Aceptación
Pruebas y análisis correctos, CI verde y reporte de cobertura publicado.
