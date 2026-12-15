# Intercambio de planes de estudio
- ID del Documento: DOC-PEDAGOGY-2026-18
- Estado: Review
- Fecha de Creación: 2026-12-15
- Última Modificación: 2026-12-15
- Fase Asociada: Fase 3
- Autor: Tunner

## 1. Resumen Ejecutivo
El profesor comparte una secuencia de lecciones mediante un archivo JSON que el alumno puede importar y ejecutar sin conexión.

## 2. Contexto
Las lecciones guiadas ya contienen pasos, frecuencias, tolerancias e instrucciones. El intercambio conserva estos datos y su orden.

## 3. Especificación
REQ-01: Exportar el catálogo como plan con versión de esquema.
REQ-02: Importar, validar y conservar planes localmente.
REQ-03: Rechazar documentos inválidos sin modificar la biblioteca.

## 4. Diseño
Dominio: plan y códec JSON con límites. Datos: almacenamiento mediante el puerto de archivos. Presentación: controles en lecciones guiadas y acceso a las lecciones importadas.

## 5. Rendimiento
Procesamiento limitado por tamaño de archivo y número de lecciones y pasos. No interviene el hilo de audio.

## 6. QA
Pruebas de ida y vuelta, entradas inválidas, versiones desconocidas y almacenamiento.

## 7. Referencias
Contrato GuidedLessonEntity y ADR-0348.
