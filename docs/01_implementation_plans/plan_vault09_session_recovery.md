# Plan VAULT-09: recuperación de sesión

- ID: PLAN-F3-VAULT-2026-831
- Fase: 3
- Estado: En Progreso
- ADR: N/A; se reutiliza el contrato de escritura atómica.
- Documento funcional: [Especificación](../03_technical_specifications/vault09_session_recovery.md)

## 1. Alcance
Guardar automáticamente la línea de tiempo tras cada edición y restaurarla al abrir la bóveda. Los archivos de audio permanecen en el catálogo.

## 2. Dependencias
Dart y el repositorio de archivos existente. La implementación local utiliza reemplazo atómico.

## 3. Ejecución
1. Definir almacenamiento versionado y cola de escrituras.
2. Conectar cambios y restauración a la bóveda.
3. Validar concurrencia, fallos y recuperación.

## 4. Rollback
Revertir la integración; el archivo de recuperación es independiente del catálogo.

## 5. Aceptación
La última escritura completa se recupera tras reiniciar. Una lectura fallida conserva la sesión inicial. Las escrituras no se solapan.
