# PLAN-QA-04-2026-01

## Metadatos del Plan

- **Título de la Implementación:** Reporte y detección de regresiones del benchmark DSP-05 en CI
- **Fase del Proyecto:** Fase 4
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0324](../04_adrs/0324_qa04_paired_benchmark_regressions.md)
- **Documento Funcional Base:** [Especificación QA-04](../03_technical_specifications/qa04_paired_benchmark_ci.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Publicar en cada PR un reporte reproducible del benchmark AOT DSP-05 y detectar regresiones comparando el commit base y el propuesto en el mismo runner, con la misma herramienta y condiciones.

### 1.2 Límites del Alcance

- **Incluido:** salida JSON de métricas existentes, cinco rondas alternadas base/head por host (Linux/macOS), comparación de medianas p50 para gate, p95 como diagnóstico, resumen y artifacts crudos.
- **Excluido:** nuevos benchmarks de frame/UI, RSS como gate, cambios al DSP/FFT, habilitar C11 por defecto, comparar entre sistemas operativos o guardar historial mutable.

## 2. Análisis de Dependencias y Tecnologías

- Reutiliza Dart AOT, el benchmark DSP-05, GitHub Actions y Python 3 estándar para comparar JSON; no añade paquetes.
- La compilación y medición permanecen fuera del callback de audio. No se introducen dependencias ni cambios de runtime de producción.
- Cada runner alterna cinco ejecuciones de base y head en la misma máquina virtual. Los límites se aplican a mediana de Dart FFT p50, procesamiento C p50 y CPU por ventana; p95/submit→snapshot sirven como diagnóstico.

## 3. Plan Paso a Paso de Ejecución

1. [x] Añadir exportación JSON estructurada sin quitar el log legible.
2. [x] Extender la matriz Linux/macOS para compilar y ejecutar cinco rondas alternadas del mismo benchmark en base y head.
3. [x] Comparar medianas de p50: regresión solo cuando el aumento supera simultáneamente 20% y 10 µs; publicar p95/submit→snapshot para diagnóstico y memoria/RSS como contexto.
4. [x] Publicar tabla Markdown como step summary y subir JSON/reporte como artifact.
5. [x] Validar el comparador con casos de igualdad, outlier aislado, ruido bajo el umbral, regresión sostenida, rondas incompletas, JSON inválido, pérdidas de ventanas, valores no finitos y rutas fuera del checkout.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `origin/qa` antes de este cambio.
- **Mitigación Inmediata:** revertir el cambio del workflow y los scripts; no afecta el código de audio ni builds de producto.

## 5. Criterios de Aceptación

- [ ] CI genera JSON completo y legible para las dos revisiones en Linux y macOS.
- [ ] Cada PR recibe un resumen con métricas base/head y estado de comparación.
- [x] Un aumento en medianas p50 que exceda los dos márgenes definidos falla el job; colas p95 se muestran sin gate para evitar jitter de runner.
- [x] Los artefactos conservan JSON de ambas revisiones y el reporte comparativo.
- [ ] Analyzer, pruebas locales del comparador y CI completa pasan.
