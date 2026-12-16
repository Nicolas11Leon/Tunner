# Plan QA-01 #31: carga explícita del motor nativo

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-QA01-NATIVE-BINDINGS-2026-31`
- **Título de la Implementación:** Pruebas de carga FFI explícita y fallback seguro
- **Fase del Proyecto:** `Global`
- **Estado:** `Validado por CI; pendiente de post-merge`
- **ADR Relacionado:** N/A; se ejercita la ABI existente sin cambios de arquitectura.
- **Documento Funcional Base:** [Especificación de NativeAudioEngineFfi](../03_technical_specifications/qa01_native_engine_bindings_coverage_31.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Mejorar la cobertura de `native_audio_engine_bindings.dart`, que CI #1541 mide en 154/226 líneas (68,1%), ejecutando el bloque de carga explícita contra la biblioteca nativa real compilada por el hook.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Lectura del manifiesto Native Assets en tests, apertura real del `.so`/`.dylib`/`.dll`, getters de disponibilidad y fallback con ruta inválida.
- **Excluido (Out-of-Scope):** Cambios a producción, ABI C, dispositivos físicos, reproducción continua, DSP, rutas de audio y nuevas dependencias.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Flutter/Dart fijados por el repositorio; se usa el manifiesto producido por `code_assets` del hook existente.
- **Riesgo Tecnológico:** Solo testing FFI multiplataforma. Se prueba un binario compilado localmente por el hook; no se empaquetan stubs ni se incorpora código C de prueba.

## 3. Plan Paso a Paso de Ejecución

1. Inspeccionar el manifiesto generado en Linux, macOS y Windows y confirmar el identificador del asset.
2. Añadir una suite focal que obtenga la ruta del binario desde el manifiesto, sin fijar rutas absolutas del host.
3. Verificar carga, getters y destrucción con el binario real; verificar también carga fallida y fallback sin hardware.
4. Ejecutar suites FFI relacionadas, análisis, formato, LOC, `git diff --check` y LCOV focal.
5. Abrir PR a `qa`, revisar todos los logs CI y corregir fallos de manera reproducible antes del merge.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `67e5af49b55dbd9295ac1d0599cb50062ff30b0e`.
- **Mitigación Inmediata:** Revertir el commit de pruebas si el hook no expone el manifiesto en una plataforma soportada; no cambiar el código de producción para acomodar tests.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] La ruta explícita usa el binario real generado por el hook y el test pasa en Linux, macOS y Windows.
- [x] La ruta explícita usa el binario real generado por el hook; Linux local pasó. CI confirmará las otras plataformas.
- [x] La ruta inválida conserva el fallback seguro; las pruebas no requieren hardware.
- [x] Tests focales 15/15, análisis, formato y `git diff --check` están limpios.
- [x] CI PR #1542 y secret scan #566 aprobaron todos los checks; LCOV oficial registra 219/226 para el binding y 73.736/82.886 combinado (+63 líneas; faltan 862).
- [ ] CI post-merge confirma el delta LCOV global.
- [ ] La issue #810 permanece abierta hasta el 90% combinado.
