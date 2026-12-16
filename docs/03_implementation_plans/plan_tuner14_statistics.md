# PLAN-F1-TUNER14-2026: Estadísticas de afinación

- Fase: 1
- Estado: En progreso
- ADR: 0362
- Documento funcional: [Especificación](../03_technical_specifications/tuner14_statistics.md)

## 1. Alcance
Guardar métricas acotadas por sesión de captura e instrumento fuera de los ajustes.

## 2. Dependencias
Dart y puerto de archivos local existente.

## 3. Ejecución
1. Definir acumulador y registros serializables de dominio.
2. Implementar almacenamiento separado con escrituras serializadas.
3. Integrar inicio, muestras y cierre de captura.
4. Validar límites, lectura, errores y análisis.

## 4. Rollback
Revertir la integración; el archivo de estadísticas es independiente.

## 5. Aceptación
Las sesiones conservan métricas por instrumento, el historial tiene límite
y un archivo inválido no se sobrescribe.
