# DOC-PEDAGOGY-2026-13: Protección de la importación de partituras

- Estado: Review
- Creación y modificación: 2026-12-11
- Fase: Global
- Autor: Codex

## 1. Resumen ejecutivo
Una partitura arrastrada solo debe iniciar una lección cuando contiene notas explícitas y reconocibles; el sistema no debe sustituirlas por un acorde inventado o cortar la secuencia silenciosamente.

## 2. Contexto y fundamento
El destino acepta archivos de partitura pero el adaptador actual genera una tríada según tonalidad cuando faltan notas y limita la secuencia a ocho. Esas notas no representan necesariamente la obra.

## 3. Especificación funcional
REQ-01: preservar todas las notas explícitas en orden. REQ-02: rechazar la partitura sin notas utilizables o con nombres no reconocidos, sin cambiar la lección activa. El resto de tipos de payload conserva su comportamiento. Este cambio no implementa la lectura MusicXML ni descompresión MXL.

## 4. Diseño técnico
Presentación valida los metadatos existentes antes de iniciar la sesión y comunica el fallo por el resultado del bus Drag & Drop. No cambia infraestructura ni dependencias.

## 5. Rendimiento
El trabajo de validación es lineal en el número de notas; no se mide latencia de archivos extensos.

## 6. QA
Probar secuencia de más de ocho notas, entradas vacías e inválidas y preservación de la sesión previa. Ejecutar regresiones de Drag & Drop y análisis estático.

## 7. Referencias
Issue #773 y contrato `StudioDropExecutionResult`.
