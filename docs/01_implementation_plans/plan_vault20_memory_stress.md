# Plan VAULT-20: presupuesto de memoria

- ID: PLAN-F3-VAULT-2026-828
- Fase: 3
- Estado: En Progreso
- ADR: N/A; se valida la arquitectura existente.
- Documento funcional: [Especificación](../03_technical_specifications/vault20_memory_stress.md)

## 1. Alcance
Validar 64 clips, el presupuesto de buffers Float32 y la liberación de referencias.

## 2. Dependencias
Dart y Flutter existentes. Sin cambios en reproducción ni ABI.

## 3. Ejecución
1. Crear activos sintéticos con buffers de tamaño conocido.
2. Verificar selección de PCM y eliminación de referencias.
3. Ejecutar regresiones de mezcla y analizar CI.

## 4. Rollback
Revertir las pruebas y documentación incorporadas.

## 5. Criterios de aceptación
La prueba verifica el presupuesto exacto de PCM y que el repositorio y la
selección de mezcla no retienen activos eliminados.
