# Metas y logros de práctica
- ID: DOC-PEDAGOGY-2026-08
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Fase 3
- Autor: Tunner

## 1. Resumen
Mostrar días consecutivos, metas semanales y logros a partir de sesiones de práctica registradas localmente.
## 2. Contexto
Los informes contienen la fecha de cada sesión. Una racha cuenta días civiles consecutivos con al menos una sesión. La semana comienza el lunes.
## 3. Requisitos
REQ-01: Contar sesiones con notas evaluadas y días consecutivos.
REQ-02: Configurar una meta semanal de sesiones.
REQ-03: Conservar logros y metas sin conexión.
## 4. Diseño
Dominio: agregación de fechas y reglas de logros. Datos: biblioteca JSON local mediante el puerto de archivos. Presentación: panel de progreso.
## 5. Rendimiento
La agregación ocurre al abrir el panel o registrar una sesión, fuera del hilo de audio.
## 6. QA
Pruebas de cambios de semana, rachas, persistencia y entradas inválidas.
## 7. Referencias
PracticeReportEntity y calendario civil local.
