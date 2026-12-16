# DOC-QA-2026-02 — Cobertura de contratos de dominio

- Estado: Approved
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor: Mantenedor Tunner

## 1. Resumen ejecutivo
Ampliar las pruebas de contratos existentes para avanzar hacia el 90 % de cobertura de core y features.

## 2. Contexto y fundamento
El reporte de CI de #1016 registra 88,32 %. Se priorizan transiciones, límites y serialización de dominio. La métrica divide líneas ejecutadas entre líneas instrumentadas.

## 3. Especificación
- REQ-01: Verificar persistencia y límites del catálogo de la Bóveda.
- REQ-02: Verificar historial de sesión y restauración de partituras.
- REQ-03: Verificar retención y serialización de ejercicios auditivos y contratos métricos.
- Los datos inválidos deben seguir el comportamiento documentado por cada contrato.

## 4. Diseño
### 4.1 Dominio
Se ejercitan las entidades existentes con datos deterministas.
### 4.2 Datos
Se usa almacenamiento en memoria.
### 4.3 Presentación
Sin cambios.

## 5. Rendimiento
Las pruebas no modifican los bucles de audio ni los costes en ejecución.

## 6. Validación
Ejecutar las pruebas específicas, análisis estático y cobertura de CI. Mantener #810 abierto hasta alcanzar el objetivo medido.

## 7. Referencias
Incidencia #810 y reporte de cobertura de #1016.
