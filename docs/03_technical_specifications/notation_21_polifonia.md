# Polifonía OMR, sistemas acoplados y revisión local

- **ID:** DOC-NOTATION-2026-876; **Estado:** Review; **Fecha de creación:** 2026-12-12; **Última modificación:** 2026-12-12; **Fase:** 3; **Autor:** Codex.

## 1. Resumen ejecutivo
La ruta geométrica actual detecta cada pentagrama como entidad aislada y reconstruye notas en secuencia. La extensión permitirá conservar simultaneidad entre voces y pentagramas acoplados, además de exponer detecciones de baja confianza para revisión manual. El procesamiento seguirá local y el original del análisis quedará disponible para comparar.

## 2. Contexto y fundamento

### 2.1 Problema
Un gran pentagrama detectado como dos staves puede producir compases sucesivos en lugar de alineados. El cursor único del reconstructor tampoco expresa por sí solo la simultaneidad; claves compartidas globalmente pueden asignarse a staff equivocado. La agrupación por proximidad sola es ambigua para partituras con muchos pentagramas.

### 2.2 Fundamento
El OMR de página completa sigue siendo un problema estructural complejo: los conjuntos de datos y representaciones no siempre son comparables, y las partituras polifónicas requieren codificar eventos simultáneos. La evidencia se evaluará en fixtures controlados con verdad-terreno. No se presentará un porcentaje sintético como exactitud en documentos reales.

## 3. Especificación funcional
- **REQ-01:** El motor mantiene un índice estable de staff y detecta si voces/notes ocurren en el mismo instante sin serializarlas por staff.
- **REQ-02:** Un acoplamiento de staves requiere evidencia geométrica explícita (alineación de sistemas/compases o conectores configurados); la distancia vertical es evidencia auxiliar y nunca suficiente por sí sola.
- **REQ-03:** Cada staff conserva clave, armadura y compás propios; cuando el formato de medida compartida no permita almacenarlos sin pérdida, el modelo debe guardar metadatos por staff o rechazar el merge de forma segura.
- **REQ-04:** El usuario puede elegir Rapidez, Equilibrio o Precisión y personalizar agrupación, límite de confianza y confirmación de baja confianza.
- **REQ-05:** Las opciones inválidas se saneen a un perfil seguro y creen un diagnóstico legible.
- **REQ-06:** La revisión y corrección crean una copia editable; la entrada y el resultado de reconocimiento son inmutables.
- **REQ-07:** Las preferencias se guardan solo localmente, se cargan offline y toleran configuración ausente, antigua o corrupta.
- **REQ-08:** Los fixtures incluyen acordes, voces concurrentes, gran pentagrama, intervalos irregulares, baja confianza y ruido; las métricas se calculan contra eventos de referencia.

## 4. Diseño técnico
Dominio: opciones tipadas, agrupación de staves, temporalización concurrente, confianza heurística con razones y sesión de revisión inmutable. Los identificadores de staff se conservan de entrada a salida. Los compases alineados se combinan únicamente si la evidencia topológica es suficiente; las diferencias de clave por staff se preservan. Datos: repositorio local de preferencias pequeño, con validación/defaults y sin almacenar PDFs ni bitmaps. Presentación: controles de perfil y ajustes avanzados, advertencias de baja confianza y comparación original/copia.

## 5. Rendimiento y límites
Trabajo O(N log N) o mejor en número de primitivas/staves mediante ordenamiento existente; sin polling ni red. La confianza es una heurística reproducible basada en evidencia disponible, no una probabilidad calibrada.

## 6. QA
Pruebas de dominio para agrupación, compases, simultaneidad, fallbacks, saneamiento y no mutación; pruebas de persistencia y widgets; precisión = TP/(TP+FP), recall = TP/(TP+FN), F1 armónica, más conteos explícitos. Registrar tamaño/versionado del fixture.

## 7. Resultados observados
Suite `test/features/universal_importer/`: 148 pruebas pasan. Suite de descomposición/arquitectura y SCC Tarjan: 7 pruebas pasan. Análisis estático: sin problemas. Fixture sintético de acorde: TP=3, FP=0, FN=0 (precisión/recall/F1=1.0). El fixture métrico adicional produce precisión=0.75, recall=0.60 y F1≈0.667. No son métricas de corpus externo ni predicen exactitud en partituras del mundo real.

## 8. Referencias
- [Colección de conjuntos de datos OMR y ground truth](https://apacha.github.io/OMR-Datasets/).
- [Audiveris: edición manual de pentagramas](https://audiveris.github.io/audiveris/_pages/guides/ui/ui_tools/staff_editing/).
- [Marco unificado para evaluar sistemas OMR (IJDAR, 2024)](https://link.springer.com/article/10.1007/s10032-024-00485-8).

## 8. Límites de evaluación
Los fixtures sintéticos verifican el comportamiento del algoritmo bajo geometrías declaradas. No sustituyen evaluación sobre escaneos, manuscritos, tipografías o ruido del mundo real; no se reportará una promesa de precisión universal.
