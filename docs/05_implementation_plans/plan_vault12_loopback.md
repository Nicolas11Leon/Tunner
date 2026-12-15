# PLAN-GLOBAL-VAULT12-2026-01

- Estado: En progreso
- Fase: Global
- ADR: docs/04_adrs/0361_vault_loopback.md
- Documento base: docs/03_technical_specifications/DOC_VAULT12_LOOPBACK.md

## 1. Alcance
Implementar calibración por ruta y grabación de una toma junto al acompañamiento. Excluye compensación de deriva entre relojes independientes.

## 2. Dependencias
Dart, Flutter y contratos de audio existentes. Sin dependencias nativas nuevas.

## 3. Ejecución
1. Definir perfil, estimador de retorno y recorte con pruebas.
2. Coordinar canal y captura, persistir perfiles y manejar cancelación.
3. Conectar controles y guardar el clip en una pista nueva.
4. Ejecutar análisis, pruebas y revisión de arquitectura; documentar límites de hardware.

## 4. Rollback
Revertir el commit de implementación; los perfiles son archivos independientes del catálogo.

## 5. Aceptación
Medición válida por ruta, rechazo de errores, ubicación sin cuantización y pruebas de regresión en verde.
