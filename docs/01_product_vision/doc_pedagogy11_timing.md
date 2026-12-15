# Feedback de tiempo en práctica
- ID: DOC-PEDAGOGY-2026-11
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Fase 3
- Autor: Tunner

## 1. Resumen
Mostrar una indicación breve del adelanto o retraso de un ataque durante la lectura.

## 2. Contexto y fundamento
La evaluación actual se publica al finalizar la nota. La diferencia temporal es el instante observado menos el previsto, en milisegundos. Un valor negativo indica adelanto. El tiempo de detección incluye la latencia de captura y análisis.

## 3. Requisitos
REQ-01: Mostrar dirección y magnitud cuando el desfase supera la tolerancia de evaluación de 80 ms.
REQ-02: Ocultar la indicación al detener la práctica o cambiar de compás.
REQ-03: Evitar repetir avisos por una nota sostenida. Sin ataque detectable no se muestra feedback.

## 4. Diseño
Dominio: cálculo de desviación y detección de cambios de nota. Datos: se utiliza la señal de altura existente. Presentación: indicador pequeño en el pentagrama y estado del ViewModel.

## 5. Rendimiento
Cálculo lineal sobre los ataques del compás al detectar un cambio; sin temporizadores de espera activa. La latencia del detector limita la precisión.

## 6. QA
Pruebas de signos, tolerancia, selección del ataque y reinicio; verificación de pintor y análisis.

## 7. Referencias
PracticeEvaluatorService y escala temporal PPQ del proyecto.
