# DOC-TUNER-2026-07: Confirmación de estabilidad tonal
- Estado: Review
- Fecha de creación: 2026-12-15
- Última modificación: 2026-12-15
- Fase: Fase 1
- Autor: Mantenedor

## 1. Resumen Ejecutivo
El afinador confirma visualmente una nota sostenida con precisión suficiente para afinar cuerdas.

## 2. Contexto y fundamento
La desviación es 1200 log2(f/f_objetivo) cents. Se acepta el intervalo cerrado [-1, 1] cent; la confirmación exige más de 600 ms consecutivos. Se mide tiempo monotónico entre observaciones de la misma nota. Una separación superior a 350 ms reinicia la medición, en línea con las siete comprobaciones de silencio de 50 ms del controlador.

## 3. Especificación funcional
- REQ-01: confirmar tras superar 600 ms dentro de tolerancia.
- REQ-02: reiniciar ante otra nota, señal inválida, silencio o desviación mayor.
- REQ-03: publicar el estado a las vistas del afinador.

## 4. Diseño técnico
### 4.1 Dominio
Detector puro con tiempo proporcionado por el llamador.
### 4.2 Infraestructura
El controlador observa eventos de tono y reinicia al detener la captura.
### 4.3 Presentación
El estroboscopio muestra la confirmación a partir de la telemetría.

## 5. Rendimiento
Estado constante y trabajo O(1) por evento; sin bucles de espera.

## 6. Validación
Pruebas de frontera temporal, tolerancia, cambios de nota, silencio e indicador; análisis y CI.

## 7. Referencias
UC-850 y la especificación del afinador histórico UC-23.
