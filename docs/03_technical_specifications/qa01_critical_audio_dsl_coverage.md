# DOC-QA-2026-870 — Cobertura de comandos y lenguaje

- Estado: Approved
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor / Revisor: Mantenedor Tunner

## 1. Resumen ejecutivo
Ampliar la cobertura de validación y compilación DSL y de comandos de audio para proteger rutas de error y operaciones de control.

## 2. Contexto
### 2.1 Problema
El LCOV de CI registra ramas sin ejecutar en los validadores y el manejador de audio.
### 2.2 Fundamento
Las pruebas ejercitan contratos existentes con estados explícitos y motores en memoria.

## 3. Especificación
- Verificar diagnósticos para nodos inválidos y fracciones límite.
- Verificar compilación de estructuras anidadas y valores de duración.
- Verificar respuestas de comandos de audio con servicios disponibles y ausentes.

## 4. Diseño
### 4.1 Dominio
Se usan los contratos actuales de AST y audio.
### 4.2 Datos
Sin acceso a hardware ni almacenamiento externo.
### 4.3 Presentación
Sin cambios de interfaz.

## 5. Rendimiento
Las pruebas son deterministas y no intervienen en el procesamiento de audio.

## 6. Validación
Ejecutar las pruebas afectadas y el análisis. Medir el LCOV combinado de CI antes de cerrar #810.

## 7. Referencias
- Incidencia #810
- LCOV del PR #1012: 71.879 de 82.018 líneas en core y features.

Se incluyen también exportaciones MIDI de varias partes y valores predeterminados para validar la serialización.

Validación local: 10 pruebas correctas. La comparación de líneas con el LCOV de #1012 identifica 315 líneas adicionales en las rutas ejercitadas; CI determinará la cobertura combinada actual.
