# NOTATION-07: cursor interpolado

- ID: DOC-NOTATION-2026-827
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen
El cursor interpola entre ticks del transporte en una capa de pintura aislada.

## 2. Fundamento
La fracción de tick es el tiempo transcurrido desde el último tick dividido
por su duración, acotada a [0,1]. La posición horizontal es margen + ancho
útil × tick / ticks del compás. La resolución del compás se obtiene del score.

## 3. Requisitos
- REQ-01: respetar PPQ y compases distintos de 4/4.
- REQ-02: repintar el cursor sin invalidar la capa estática.
- REQ-03: detener la animación al pausar o desmontar el widget.

## 4. Diseño
El coordinador expone la posición fraccional. Un ticker de Flutter notifica
al pintor dinámico dentro de un RepaintBoundary independiente. La partitura
estática conserva su propia capa.

## 5. Rendimiento
El ticker sigue la frecuencia de pantalla y solo funciona durante reproducción.
No se reconstruye la geometría musical en cada frame del cursor.

## 6. Validación
Pruebas de posición temporal, resolución y separación de repintado; análisis
estático y regresiones de notación.

## 7. Referencias
[Coordinador](../../lib/features/sheet_music/domain/score_playback_coordinator.dart).
