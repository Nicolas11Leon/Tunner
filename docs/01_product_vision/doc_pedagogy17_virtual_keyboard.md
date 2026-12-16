# Práctica con teclado virtual
- ID: DOC-PEDAGOGY-2026-17
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Fase 3
- Autor: Tunner

## 1. Resumen
El estudiante completa lecciones guiadas mediante teclas táctiles o QWERTY.
## 2. Contexto
El evaluador de lecciones recibe altura y duración. Las teclas producen alturas de concierto según la referencia A4 del estudio.
## 3. Requisitos
REQ-01: Seleccionar una lección y sostener notas virtuales.
REQ-02: Liberar notas al soltar teclas o cerrar la vista.
REQ-03: Separar la entrada virtual de la captura de micrófono durante la práctica.
## 4. Diseño
Dominio: conversión MIDI existente. Presentación: teclado con eventos de puntero y teclado físico. El ViewModel entrega tramas al evaluador y usa el sintetizador local.
## 5. Rendimiento
Las tramas de evaluación se envían cada 50 ms mientras una tecla está presionada. El temporizador se cancela al soltarla.
## 6. QA
Pruebas de correspondencia de teclas, ciclo de pulsación y liberación y análisis.
## 7. Referencias
GuidedLessonEvaluator y PitchConverter.
