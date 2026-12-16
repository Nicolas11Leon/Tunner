# Evaluación adaptativa sobre partituras

- ID: DOC-PEDAGOGY-2026-01
- Estado: Review
- Fecha: 2026-12-15
- Fase: Fase 3
- Autor: Mantenedor

## 1. Resumen
La práctica compara ataques y alturas con las notas escritas y ofrece resultados por nota según el perfil del estudiante.

## 2. Fundamento
El desfase es tiempo observado menos tiempo escrito en milisegundos. Los cents se calculan como 1200 log2(f/f objetivo). La transposición se aplica antes de comparar alturas. La ventana rítmica es el 16% del pulso (80 ms a 120 BPM), limitada a 40–120 ms. La tolerancia tonal procede del perfil y su reducción por aciertos consecutivos.

## 3. Requisitos
- Asociar ataques de altura a notas de la medida por altura y cercanía temporal.
- Registrar desfase en ms y desviación en cents por nota.
- Usar la tolerancia del perfil al puntuar y actualizar la racha por nota evaluada.
- El silencio y los ataques sin asociación no cuentan como aciertos.

## 4. Diseño
El dominio asocia tiempos; el transporte aporta la posición de su reloj y la evaluación existente calcula las puntuaciones. La interfaz consume los informes por nota.

## 5. Rendimiento
Se limita la búsqueda a la medida activa. No se realizan operaciones de disco en la captura.

## 6. Validación
Pruebas de ataques tempranos, tardíos, silencio, transposición y tolerancia adaptativa.

## 7. Referencias
Contrato de evaluación de práctica y motor de andamiaje del perfil.
