# DOC-DJ-2026-07: Ganancia por stem

## Metadatos
- Estado: Review
- Fecha: 2026-12-15
- Fase: Fase 1
- Autor: Mantenedor

## 1. Resumen
Cada deck ofrece ganancia y mute independientes para voces, batería, bajo y melodía.

## 2. Fundamento
La ganancia lineal pertenece a [0, 1]. El mute produce ganancia efectiva cero y conserva el valor elegido para restaurarlo al desactivar mute.

## 3. Requisitos
- REQ-01: limitar valores finitos al rango permitido y rechazar valores no finitos.
- REQ-02: aplicar cambios solo al stem y deck seleccionados.
- REQ-03: conectar los controles al estado consumido por el procesador de audio.

## 4. Diseño
El estado inmutable conserva ganancias y mutes. Las acciones actualizan el deck y la interfaz notifica al mezclador existente.

## 5. Rendimiento
La actualización de un parámetro tiene coste constante; el procesamiento de audio conserva su ruta actual.

## 6. Validación
Pruebas de rango, mute, independencia y controles. Análisis y CI.

## 7. Referencias
UC-855 y especificación de la consola DJ.
