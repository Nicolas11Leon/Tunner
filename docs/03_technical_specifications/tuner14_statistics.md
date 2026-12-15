# DOC-TUNER-2026-14: Estadísticas de afinación

- Estado: Review
- Fecha: 2026-12-15
- Fase: 1
- Autor: Equipo Tunner

## 1. Resumen
Conservar un resumen de cada captura del afinador por instrumento sin aumentar
el tamaño de la entidad de ajustes.

## 2. Fundamento
Para n observaciones válidas, la desviación absoluta media es
sum(|c_i|)/n y la precisión es 100 × n_en_tolerancia/n. La tolerancia de
5 cents coincide con la indicación del afinador esencial. Las métricas cuentan
observaciones del detector, no notas musicales.

## 3. Requisitos
- REQ-01: agrupar observaciones por instrumento en cada sesión de captura.
- REQ-02: conservar hasta 200 sesiones en un archivo independiente.
- REQ-03: ignorar silencio y valores no finitos; preservar datos ante errores.

## 4. Diseño
Un acumulador de dominio usa memoria constante por instrumento. Un puerto
serializa el historial en JSON mediante el acceso local existente. La captura
inicia el acumulador al activarse y lo finaliza al detenerse.

## 5. Rendimiento
Cada muestra actualiza contadores sin E/S. Se escribe al finalizar la sesión.

## 6. Validación
Pruebas de agregación, límite, serialización y errores de almacenamiento.

## 7. Referencias
Fórmula de cents: 1200 log2(f/f_ref).
