# Glosario musical interactivo
- ID: DOC-PEDAGOGY-2026-15
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: Fase 3
- Autor: Tunner

## 1. Resumen
Consultar términos musicales y escuchar ejemplos locales desde el estudio.
## 2. Contexto
Las definiciones de intervalos, armonía y ritmo se comprenden mejor con ejemplos audibles. Los números MIDI se convierten a frecuencia mediante la conversión canónica del proyecto.
## 3. Requisitos
REQ-01: Buscar términos por nombre y categoría.
REQ-02: Reproducir ejemplos de notas y ritmo sin conexión.
REQ-03: Cancelar la secuencia al cerrar el glosario.
## 4. Diseño
Dominio: catálogo de términos y ejemplos. Presentación: búsqueda y controles. Audio: sintetizador existente mediante el ViewModel.
## 5. Rendimiento
Catálogo local pequeño; los sonidos se programan con temporizadores cancelables.
## 6. QA
Pruebas de búsqueda, ejemplos y navegación; análisis estático.
## 7. Referencias
PitchConverter y sintetizador del estudio.

Los ejemplos se renderizan como WAV local en un ejecutor de cómputo. Las frecuencias usan A4 = 440 Hz y f = 440 × 2^((midi−69)/12). La suma se normaliza por el número máximo de voces simultáneas y usa rampas de 10 ms para evitar discontinuidades.
