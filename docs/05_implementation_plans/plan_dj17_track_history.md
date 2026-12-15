# PLAN-GLOBAL-DJ-2026-17 — Historial DJ
- Fase: Global
- Estado: En Progreso
- ADR: N/A; se utilizan los contratos existentes.
- Documento: [Historial](../01_product_vision/doc_dj17_track_history.md)

## 1. Alcance
Registrar inicios de pistas y exportar TXT/M3U desde la consola DJ.

## 2. Dependencias
Dart, Flutter y repositorio de archivos existentes. Sin dependencias nativas nuevas.

## 3. Ejecución
1. Definir entradas, límites y serialización.
2. Registrar transiciones de reproducción en el orquestador.
3. Exponer historial y exportación en la consola.
4. Ejecutar pruebas, análisis y verificaciones de arquitectura.

## 4. Rollback
Revertir el commit de historial DJ; la reproducción conserva su contrato.

## 5. Aceptación
Orden estable, sin duplicados al pausar, exportaciones válidas y pruebas aprobadas.
