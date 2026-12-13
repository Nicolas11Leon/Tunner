# Plan NOTATION-21: polifonía y sistemas acoplados en OMR

- **ID:** PLAN-FASE3-NOTATION-2026-876; **Fase:** 3; **Estado:** Completado (verificaciones locales; CI pendiente).
- **ADR:** [ADR-0271](../04_adrs/0271_omr_polifonia_revision_local.md).
- **Documento funcional:** [Especificación NOTATION-21](../03_technical_specifications/notation_21_polifonia.md).

## 1. Alcance y objetivos

### 1.1 Objetivo primario
Representar simultaneidad y voces detectadas por el OMR sin serializar el gran pentagrama, permitiendo revisar y corregir detecciones en una sesión local e inmutable respecto de la fuente.

### 1.2 Límites
- **Incluido:** agrupación conservadora de pentagramas en sistemas; asociación de compases y eventos simultáneos; opciones de reconocimiento (Rapidez, Equilibrio, Precisión y ajustes avanzados); umbral y advertencias de confianza; correcciones sobre una copia; persistencia local de preferencias; fixtures sintéticos y métricas observadas.
- **Excluido:** OCR general de texto, manuscritos, reconocimiento con modelos de red, edición del PDF/imagen fuente y flujo multipágina/repeticiones de NOTATION-02.

## 2. Dependencias y tecnologías
- Dart/Flutter y dependencias actuales; sin paquetes nuevos, red ni FFI.
- El dominio OMR mantiene procesamiento determinista en Dart puro. La UI presenta opciones y una revisión separada.
- Sin ejecución en el hilo de audio.

## 3. Ejecución
1. Añadir modelos de perfil/opciones y agrupador geométrico puro, con umbrales validados y valores seguros.
2. Hacer que la reconstrucción conserve el orden de pentagramas, sus compases alineados y `staff`/`voice`; mantener fallback de pentagrama aislado cuando no hay evidencia suficiente.
3. Añadir evaluación de confianza explicable y sesión de revisión/corrección que deriva una copia y conserva la salida original.
4. Persistir las preferencias locales con lectura retrocompatible y saneamiento ante JSON o valores inválidos.
5. Integrar controles en importación y añadir fixtures para acordes, voces simultáneas, gran pentagrama, espacios irregulares y baja confianza/ruido.
6. Medir precisión y recall sobre la verdad-terreno sintética; ejecutar pruebas relevantes, análisis y CI.

## 4. Rollback
- **Punto de restauración:** `da3b3789962b7fd9c31a44759731d7741f3682a0` (qa).
- **Mitigación:** retirar la opción de agrupación/revisión y revertir el commit; archivos de entrada permanecen de solo lectura.

## 5. Criterios de aceptación
- Ningún grupo se crea solo por distancia; falta de evidencia deja pentagramas independientes e informa incertidumbre.
- Los eventos simultáneos comparten posición temporal y conservan `staff`/`voice`; clave y armadura no se filtran entre pentagramas.
- Los perfiles y controles avanzados permiten ajustar agrupación y umbral; valores fuera de rango se restablecen y se diagnostican.
- Correcciones no mutan ni el documento fuente ni el resultado original de análisis.
- Fixtures reportan conteos TP/FP/FN y precisión/recall/F1, sin extrapolar su resultado a partituras reales.
- Documentación, pruebas y análisis estático pasan; cambios de fuente por archivo permanecen bajo 700 LOC.

## 6. Estado y resultados
Implementación realizada en `codex/notation21-polyphony-controls`. `flutter analyze --no-pub` no reportó problemas; las 148 pruebas del importador y las 7 pruebas combinadas de arquitectura/Tarjan pasan. `git diff --check` pasa. Se añadieron dos unidades `part/part of` privadas para respetar el límite de tamaño y ambas quedaron en la lista de deuda arquitectónica explícita. CI remoto pendiente.

En el fixture sintético de acorde: TP=3, FP=0, FN=0; precisión=1.0, recall=1.0 y F1=1.0. En el fixture métrico con TP=3, FP=1, FN=2: precisión=0.75, recall=0.60, F1≈0.667. Estos resultados validan fixtures declarados, no precisión general en partituras reales.
