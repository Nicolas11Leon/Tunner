# VAULT-09: recuperación automática de sesión

- ID: DOC-VAULT-2026-831
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen
La bóveda guarda el estado de la línea de tiempo tras cada edición y restaura la última versión completa al abrir.

## 2. Contexto
Una terminación inesperada puede interrumpir una escritura. El repositorio local reemplaza el archivo de forma atómica, conservando la versión anterior hasta completar el reemplazo.

## 3. Requisitos
REQ-01: serializar cambios sin escrituras simultáneas. REQ-02: recuperar un documento válido y versionado. REQ-03: ignorar documentos corruptos. REQ-04: reintentar fallos de escritura mientras la sesión siga abierta. Una interrupción antes de completar una escritura conserva la última versión confirmada.

## 4. Diseño
El dominio serializa la línea de tiempo. La capa de datos administra la cola y el archivo de recuperación. El ViewModel restaura solo si no hubo ediciones ni se proporcionó una sesión inicial.

## 5. Rendimiento
Se agrupan cambios pendientes durante una escritura. No se guardan muestras PCM en el documento ni se realiza trabajo en el hilo de audio.

## 6. Validación
Probar escrituras concurrentes, reinicio, corrupción, fallo de almacenamiento y edición durante la lectura inicial.

## 7. Referencias
[Escritura atómica](../../lib/core/file_system/data/atomic_file_writer.dart).
