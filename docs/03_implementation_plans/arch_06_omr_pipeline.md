# Plan ARCH-06: Modularización del motor OMR

## Metadatos del Plan
- **ID:** PLAN-GLOBAL-OMR-2026-06
- **Fase:** Global
- **Estado:** Completado (pendiente de revisión)
- **ADR:** [ARCH-06](../04_adrs/arch_06_omr_pipeline.md)
- **Documento funcional:** [Especificación](../01_specs/arch_06_omr_pipeline.md)

## 1. Alcance y objetivos
### 1.1 Objetivo primario
Separar detección de pentagramas, reconocimiento gráfico y reconstrucción rítmica sin cambiar la API ni los resultados; limitar cada fuente modificada a 700 líneas.
### 1.2 Límites
Incluye modelos y etapas OMR; excluye algoritmos nuevos, UI, dependencias y cambios de producto.

## 2. Dependencias y tecnologías
Se mantienen el SDK y las dependencias fijadas por el repositorio. Sin FFI, red ni nuevos procesos. La ejecución sigue siendo síncrona y local.

## 3. Plan paso a paso
1. Establecer línea base de pruebas y extraer modelos y detección de pentagramas; ejecutar pruebas.
2. Extraer reconocimiento de glifos y componentes raster; ejecutar pruebas.
3. Extraer reconstrucción de notas y ritmo; ejecutar pruebas.
4. Ejecutar análisis estático y pruebas OMR, comprobar longitud y documentar resultados. Resultado: 22 pruebas OMR y 15 de arquitectura aprobadas; análisis completo sin incidencias; máximo 613 líneas por archivo modificado.
No se modifican infraestructura ni presentación.

## 4. Rollback
Revertir el commit resultante para regresar al punto `bc05b08561523ed87d32289b8a340230e8eec96f`.

## 5. Criterios de aceptación
API, errores y resultados preservados; pruebas OMR y análisis pasando; archivos modificados con máximo de 700 líneas; documentación y ADR disponibles. La aprobación del mantenedor corresponde a la revisión del PR.
