# DOC-PEDAGOGY-2026-03 — Catálogo auditivo
- Estado: Review
- Fecha de creación y modificación: 2026-12-15
- Fase: Fase 3
- Autor: Mantenedor de Tunner

## 1. Resumen ejecutivo
Amplía el entrenamiento auditivo con reconocimiento de tríadas, séptimas y progresiones.

## 2. Contexto y fundamento
El entrenador actual reconoce intervalos. Los acordes se describen mediante semitonos desde la raíz; en temperamento igual f(n)=f(0)·2^(n/12). Las progresiones encadenan acordes con raíces relativas.

## 3. Especificación
REQ-01: ofrecer preguntas de intervalos, tríadas, séptimas y progresiones con opciones y respuesta.
REQ-02: reproducir el estímulo y revelar la solución después de responder.
REQ-03: preservar el entrenador de intervalos y sus controles.
Ante una respuesta incorrecta se muestra la solución; al cerrar se detiene el audio.

## 4. Arquitectura
Dominio: catálogo puro de fórmulas y generación de preguntas. Datos: reutilizar el transporte de audio local. Presentación: vista del catálogo y controles del entrenador en componentes separados.

## 5. Rendimiento
Generar un número acotado de notas por pregunta; temporizadores cancelables sin espera activa. La latencia de reproducción depende del transporte existente.

## 6. Validación
Pruebas de fórmulas, opciones, reproducción y navegación; análisis y CI de arquitectura.

## 7. Referencias
ADR 0355 y caso de uso 847.
