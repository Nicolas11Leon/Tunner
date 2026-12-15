# Especificación técnica QA-01: Cobertura LCOV de `core/` y `features/`

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-018`
- **Título Oficial:** Cobertura de líneas verificable para `lib/core/` y `lib/features/`
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Mantenedor de Tunner

## 1. Resumen Ejecutivo

QA-01 eleva y hace cumplir una cobertura de líneas LCOV mínima del 90% en el núcleo compartido y las funcionalidades de Tunner. La línea base local en `qa` fue 65.104 de 77.770 líneas (`83,71%`) en 771 archivos, generada por 4.039 pruebas aprobadas y 37 omitidas. El trabajo requiere cubrir al menos 4.889 líneas adicionales con pruebas de comportamiento.

La medición debe ser reproducible en los cuatro shards de CI, limitarse a `lib/core/` y `lib/features/`, y publicar denominadores además de porcentajes para evitar métricas engañosas. El gate vigente de 70% sobre todo `lib/` no demuestra el criterio QA-01.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El workflow actual fusiona los reportes de los shards y aplica un umbral del 70% al código fuente general. Eso permite integrar cambios con cobertura inferior al objetivo de QA-01 y mezcla los árboles en alcance con módulos fuera del issue. El porcentaje citado por el issue (`83,01%`) está desactualizado frente a la ejecución actual, por lo que el registro del issue debe corregirse con la nueva medición.

Los módulos con mayor espacio de mejora en la línea base incluyen `core/file_system` (58,4%), `core/theme` (62,4%), `features/customization` (66,8%), `core/packaging` (69,6%) y `features/song_library` (76,6%). La prioridad final se basa en criticidad y código ejecutable sin cobertura, no solo en el porcentaje.

### 2.2 Fundamento de Medición

Para cada archivo, LCOV informa `LF` (líneas ejecutables encontradas) y `LH` (líneas ejecutables cubiertas). La cobertura combinada se calcula como:

$$C = 100 \times \frac{\sum LH_{core} + \sum LH_{features}}{\sum LF_{core} + \sum LF_{features}}$$

La unión de shards suma contadores de ejecución para cada par ruta/línea antes de calcular `LF` y `LH`; una línea se cuenta una sola vez en el denominador y se considera cubierta si al menos un shard la ejecutó.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** CI fusiona artefactos LCOV de todos los shards por `SF` normalizado y línea, sin duplicar el denominador.
- **REQ-02:** El verificador incluye exclusivamente fuentes bajo `lib/core/` y `lib/features/`.
- **REQ-03:** La salida expone `LH/LF` y porcentaje combinado, además de los porcentajes separados de `core/` y `features/`.
- **REQ-04:** El gate rechaza un reporte vacío, sin registros válidos, con contadores inconsistentes o debajo de 90%.
- **REQ-05:** Las pruebas agregadas validan comportamiento observable y cubren rutas normales, límites y fallos en módulos priorizados.
- **REQ-06:** El gate de 90% se activa en el mismo cambio que aporta cobertura suficiente, sin dejar `qa` bloqueada por un umbral imposible.

### 3.2 Casos de Borde y Condiciones de Error

- Falta un artefacto de shard o el reporte no contiene ningún registro de `core/` o `features/`.
- Se repite la misma línea LCOV entre varios shards.
- El reporte incluye rutas con separadores Windows o rutas absolutas; no deben alterar el filtro de prefijos.
- `LF` es cero, `LH` supera `LF`, o valores LCOV son inválidos.
- Una línea se ejecuta en un shard y no en otros; el resultado unido debe marcarla cubierta.
- Cobertura combinada supera 90% aunque uno de los árboles quede por debajo; el informe muestra ambos valores para detectar desequilibrios.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

No se modifica código de dominio de producción. Las pruebas usan contratos y entidades existentes para validar invariantes sin depender de Flutter cuando sea posible.

### 4.2 Capa de Infraestructura / Datos

Se mantiene el pipeline local de cuatro shards. El merge de LCOV debe normalizar rutas de archivos y unir líneas de forma determinista. No se añaden servicios, dependencias ni trabajo en tiempo real.

### 4.3 Capa de Presentación

Las pruebas de UI usan `WidgetTester`, viewports explícitos y aserciones semánticas/visuales relevantes. Evitan esperas temporales y no requieren micrófono ni dispositivos de audio reales.

## 5. Criterios de Rendimiento y Benchmarking

- El gate debe completar el análisis LCOV en menos de 30 segundos en el runner Ubuntu estándar.
- La cobertura se calcula en CI sin volver a ejecutar pruebas durante la fase de merge de artefactos.
- No se introduce polling ni asignación masiva adicional en ejecución de producto.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Unit tests del parser y fusionador para inclusión, deduplicación, rutas y LCOV inválido.
- [ ] Pruebas nuevas en módulos de mayor criticidad y deuda real medida.
- [ ] Suite completa Flutter con LCOV fusionado por los cuatro shards.
- [ ] Cobertura combinada `core/` + `features/` >=90%; porcentajes por árbol publicados.
- [ ] `flutter analyze --no-fatal-infos`, cero SCC nuevos y LOC por archivo <=700.

## 7. Referencias Técnicas y Bibliografía

1. Formato LCOV utilizado por `flutter test --coverage` (`SF`, `DA`, `LF`, `LH`, `end_of_record`).
2. Workflow de CI: `.github/workflows/ci.yml`.
3. Issue [QA-01 #810](https://github.com/Nicolas11Leon/Tunner/issues/810).

### Validación del explorador y el prompt

La siguiente etapa comprueba acciones visibles del árbol de carpetas y navegación del autocompletado mediante pruebas de widgets. La cobertura focal se informa por archivo; la aceptación final depende de la medición global de los cuatro shards.
