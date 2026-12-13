# PLAN-DSP-07-2026-001: Caracterización y mejora de calidad WSOLA

- **Título de la Implementación:** Validar y reducir artefactos WSOLA en el rango de tempo soportado
- **Fase del Proyecto:** Fase 4
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR 0285](../04_adrs/0285_wsola_quality_characterization.md)
- **Documento Funcional Base:** [Especificación DSP-07](../03_technical_specifications/DOC_DSP_07_wsola_quality.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Medir el WSOLA nativo ya integrado por pista y eliminar solo defectos audibles reproducibles en audio mono y estéreo a ratios 0.5, 0.85, 1.15 y 2.0, preservando pitch, duración, transientes, balance estéreo y seguridad del callback.

### 1.2 Límites del Alcance

- **Incluido:** corpus sintético determinista; mediciones de pitch, discontinuidad, transientes, balance L/R y tiempo de ejecución; pruebas de estado entre bloques y cambios de ratio; correcciones pequeñas respaldadas por evidencia.
- **Excluido:** sustituir WSOLA por phase vocoder o biblioteca externa; cambiar la API FFI o el formato de archivos; rediseñar el grafo de audio.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones:** conservar toolchain C11 y Flutter/Dart configurados por el repositorio; no añadir dependencias.
- **Riesgo tecnológico:** no se introduce FFI nuevo. Todo el cómputo permanece en el worker/callback C11 existente; la prueba de conveniencia mono puede asignar fuera de la ruta de tiempo real.
- **Riesgo principal:** tolerancias calibradas con tonos pueden ocultar errores en transientes y material estéreo. Se comparará contra señales de referencia y se informarán límites por tipo de señal.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Corpus y línea base
- [x] Generar señales deterministas mono/estéreo: tonos simples y compuestos, impulsos/percusivos y canales con contenido distinto.
- [x] Medir ratios 0.5, 0.85, 1.15 y 2.0, longitud, pitch en regiones estables, salto entre muestras, conservación de transientes y balance L/R.
- [x] Ejecutar fragmentación en bloques, cambios de ratio, entrada parcial, silencio y EOF con el mismo estado persistente.

### Paso 2: Diagnóstico y corrección
- [x] Identificar defectos repetibles y guardar línea base numérica antes de modificar el DSP.
- [x] Corregir el error de selección estéreo medido; la búsqueda ahora puntúa ambos canales.
- [x] Corregir la pérdida de transiente reproducible a 2.0x y guardar línea base numérica.
- [x] Verificar que el código añadido tiene trabajo acotado y no añade asignaciones, locks o espera activa.

### Paso 3: Validación y documentación
- [x] Ejecutar build CMake Linux, `flutter analyze --no-pub` y prueba Flutter del grafo dirigida.
- [ ] Ejecutar builds Android y Sonar y verificar CI completo.
- [x] Registrar hardware, compilador, block size, ratios, métricas y resultados en el spike de calidad.
- [x] Actualizar UC-226 y la especificación con el comportamiento observado y los límites reales.

## 4. Estrategia de Rollback

- **Punto de restauración:** commit base del branch al iniciar la implementación.
- **Mitigación inmediata:** revertir únicamente el cambio DSP; conservar el procesador WSOLA existente y su ruta sin Key Lock.

## 5. Criterios de Aceptación

- [x] Corpus reproducible y resultados de referencia adjuntos al spike.
- [x] Pruebas de límites de ratio, mono/estéreo, transientes, silencio, EOF y estado incremental pasan de forma determinista.
- [x] Sin regresión de pitch/duración, salto de bloque, balance estéreo o tiempo de render del grafo respecto al presupuesto.
- [x] Cero asignaciones, locks y busy-waiting añadidos al callback por el detector y la selección de fase.
- [ ] Pruebas, análisis, builds Linux/Android y Sonar pasan; plan, especificación, UC y ADR están actualizados.


## Organización de implementación

El código WSOLA se encuentra en `native/engine/tunner_wsola.c`; las fuentes C del motor DJ FX están divididas por responsabilidad y se registran tanto en CMake como en `hook/build.dart`.
