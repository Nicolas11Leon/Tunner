# DOC-PEDAGOGY-2026-19 — Cálculo de informes
- Estado: Review
- Fecha de creación y modificación: 2026-12-15
- Fase: Fase 3
- Autor: Mantenedor de Tunner

## 1. Resumen ejecutivo
El cálculo de informes extensos se ejecuta fuera del hilo de interfaz en plataformas con Isolates.

## 2. Contexto y fundamento
El evaluador recorre las notas para agregar puntuaciones de afinación, ritmo y duración. El coste crece con la cantidad de notas.

## 3. Especificación
REQ-01: capturar una instantánea al finalizar la toma.
REQ-02: conservar la fórmula y el orden de los informes.
Los errores de cálculo se comunican y no generan informes parciales.

## 4. Arquitectura
Dominio: trabajo de cálculo puro. Infraestructura: ejecutor de Isolates existente. Presentación: publica el informe al completar.

## 5. Rendimiento
La agregación sale del hilo principal; copiar la instantánea tiene coste lineal. En web el ejecutor existente puede usar el hilo principal.

## 6. Validación
Comparar resultados síncronos y asíncronos y comprobar orden, ausencia de datos y arquitectura.

## 7. Referencias
ADR 0357 y UC-849.
