# DOC-TUNER-2026-17 — Catálogo de afinaciones

- Estado: Review
- Fecha de creación y modificación: 2026-12-15
- Fase: Global
- Autor: Equipo Tunner

## 1. Resumen ejecutivo
El afinador ofrece referencias de cuerdas al aire para instrumentos con afinaciones estándar y alternativas.

## 2. Contexto y fundamento
La detección cromática no indica por sí sola qué cuerda se desea afinar. El catálogo organiza alturas de concierto en números MIDI. Para una referencia La4 de frecuencia A, f(n) = A × 2^((n−69)/12). Un semitono equivale a 100 cents.

## 3. Especificación funcional
- REQ-01: Mostrar presets por instrumento y nombres de cuerdas con octava.
- REQ-02: Reproducir la referencia de cada cuerda con el diapasón seleccionado.
- REQ-03: Incluir Drop D, DADGAD, Open G, guitarras de siete y ocho cuerdas y cuerdas de orquesta.
- Si no hay instrumento compatible, indicar ausencia de referencias. Detener el tono al cerrar el selector.

## 4. Diseño técnico
### 4.1 Dominio
Catálogo inmutable de alturas MIDI en orden físico de cuerdas; el ukelele puede tener orden reentrante.
### 4.2 Infraestructura
Se reutiliza el sintetizador local del afinador; no se modifica la captura.
### 4.3 Presentación
Selector de presets y botones de referencia en el modal de instrumento.

## 5. Rendimiento
El catálogo es estático. No se realizan cálculos en el bucle de audio ni se crean hilos.

## 6. Validación
Verificar alturas, orden físico, frecuencia según diapasón y selección visual. Ejecutar análisis y pruebas de regresión.

## 7. Referencias
Convención MIDI: La4 = 69; Do4 = 60. Temperamento igual de doce semitonos.
