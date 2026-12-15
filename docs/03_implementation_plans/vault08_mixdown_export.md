# Plan de exportación de mezcla

- ID: PLAN-GLOBAL-VAULT-2026-08
- Fase: Fase 4
- Estado: En Progreso
- ADR: N/A; se reutiliza el adaptador local de FFmpeg existente.
- Documento funcional: ../03_technical_specifications/vault08_mixdown_export.md

## 1. Alcance
Añadir formatos de audio y progreso a la exportación de la bóveda. Conservar el WAV de 16 bits utilizado en reproducción.

## 2. Dependencias
Dart y Flutter del proyecto; FFmpeg local para formatos comprimidos. La disponibilidad del ejecutable depende del dispositivo y se comunica al usuario.

## 3. Ejecución
1. Definir formatos y contrato de progreso.
2. Renderizar en isolate y codificar localmente.
3. Mostrar avance y errores en la vista.
4. Validar archivos, regresiones, análisis y CI.

## 4. Rollback
Revertir la entrega sobre la base qa.

## 5. Aceptación
Formatos válidos, errores explícitos, interfaz responsiva y checks aprobados.
