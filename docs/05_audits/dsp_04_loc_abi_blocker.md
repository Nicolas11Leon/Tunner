# Auditoría DSP-04: límite de archivos y compatibilidad binaria

> Registro histórico del primer bloqueo de #867 en `20106f12`. La corrección restauró la cabecera pública, extrajo unidades C y conectó el ajuste a la consola maestra. El [plan de modularización](../01_implementation_plans/plan_dsp_04_modularizacion_abi.md) documenta el diseño y su validación.


- **ID del Documento:** DOC-DSP-2026-650-BLOQUEO
- **Título Oficial:** Bloqueos de LOC y ABI del motor C11
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-11
- **Última Modificación:** 2026-12-11
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Equipo Tunner

## 1. Resumen Ejecutivo

El PR DSP-04 no está listo para integración: la verificación de 700 líneas rechaza dos fuentes C modificadas y la implementación actual altera la estructura pública del secuenciador. Se proponen dos refactorizaciones previas y una corrección de DSP-04 como PR separados; no se debe modificar ni eludir el verificador.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

En la base `b5b6b079ef59cd33bd824ca0bf24db926a5c6de0`, `tunner_audio_engine.c` tiene 2.895 líneas físicas y `tunner_sequencer.c` 1.168. En el PR con cabecera `24025110` tienen 2.923 y 1.193; aun moviendo las pocas líneas nuevas de rampas, ambos exceden ampliamente 700. El mínimo aritmético a extraer de los archivos actuales es 2.223 y 493 líneas, respectivamente; código compartido y declaraciones pueden exigir más. La regla se aplica a fuentes cambiadas, por lo que un PR previo que toque cualquiera de estos archivos debe dejar ese archivo y cada módulo nuevo dentro del límite.

`TunnerSequencer` es una estructura definida en una cabecera pública instalada; `tunner_sequencer_init` admite una instancia preasignada por el consumidor. Los seis campos de rampa insertados por DSP-04 cambian el tamaño y los desplazamientos de los campos posteriores. Un cliente compilado con la cabecera anterior puede proporcionar una instancia demasiado pequeña, con riesgo de corrupción de memoria. La opacidad del puntero usado desde Dart no garantiza compatibilidad para consumidores C. El estado de las rampas requiere un diseño específico compatible con esa ABI o una migración de ABI versionada y coordinada; no se ha validado todavía una solución compatible para instancias preasignadas.

### 2.2 Fundamento Técnico

Las rampas requieren estado persistente por instancia entre callbacks. Un estado global compartido no conserva el aislamiento entre instancias; asignarlo o bloquear durante el callback incumpliría los requisitos de tiempo real. Ninguna de estas alternativas se asume válida sin diseño y pruebas.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Cada fuente nueva o modificada satisface la verificación vigente de 700 líneas sin modificarla.
- **REQ-02:** Las refactorizaciones preservan símbolos exportados, disposición y semántica de tipos públicos, y el resultado PCM bajo entradas idénticas.
- **REQ-03:** El procesamiento conserva estado por instancia, memoria determinista y cero asignaciones o bloqueos en callback.
- **REQ-04:** DSP-04 prueba continuidad, reversión, stereo, duración multibloque y el contrato binario anterior.

### 3.2 Casos de Borde y Condiciones de Error

Validar instancias de secuenciador preasignadas con la cabecera anterior, múltiples instancias simultáneas, reinicialización, cambio de frecuencia, eventos en límite de bloque, y todas las plataformas de compilación admitidas. La posible versión de ABI nueva requiere aprobación explícita y coordinación de consumidores.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Sin cambios previstos en dominio Dart.

### 4.2 Capa de Infraestructura / Datos

Secuencia propuesta, cada PR contra `qa` después del anterior y con plan y ADR antes de modificar código:

1. **PR previo A — división del motor:** extraer en unidades C normales de tamaño válido ciclo de vida/dispositivos, cola/comandos, fuentes/clips, mezcla/render y medición. Crear contratos privados para el estado compartido sin cambiar la API pública. Mantener exactamente una implementación de miniaudio; adaptar `hook/build.dart`, `native/engine/CMakeLists.txt` y la prueba de tiempo real. Preservar salida y ABI de la base.
2. **PR previo B — división del secuenciador:** separar matemáticas de tempo, configuración/cola, transporte y render; mantener la disposición pública original y probar tanto inicialización preasignada como creación/destrucción. Actualizar todos los builds y pruebas sensibles a archivos.
3. **PR DSP-04 — rebase y revisión:** aplicar un módulo privado de rampa sobre las unidades ya divididas; resolver primero cómo proporcionar estado persistente por instancia sin cambiar `TunnerSequencer`, o definir una migración de ABI explícita y acordada. Agregar pruebas para consumidores compilados con cabecera anterior. Integrar solo después de las verificaciones completas.

Esta división requiere diseñar fronteras de estado y dependencias internas, no solo mover código textual. No se propone incluir archivos `.c` como texto para maquillar LOC ni manipular el verificador. El destino exacto de cada función y el costo de llamada en audio deben medirse durante los PR previos.

### 4.3 Capa de Presentación

Sin cambios previstos en Flutter UI.

## 5. Criterios de Rendimiento y Benchmarking

Comparar tiempo por callback y carga representativa antes/después, incluyendo varios tracks y buses; verificar cero `malloc`, `free` y mutex con la sonda existente. Preservar la construcción en Linux, Android, Windows y Apple. Sin resultados de benchmark de la partición, no se afirma equivalencia de rendimiento.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Verificador LOC real sobre cada PR y build nativo en plataformas soportadas.
- [ ] Comparación de símbolos exportados y pruebas `sizeof`/`offsetof` frente a la cabecera base; prueba de consumidor C compilado contra ella.
- [ ] Regresión PCM y sonda de tiempo real; pruebas de DSP-04 y `flutter analyze --no-pub`.
- [ ] CI completo verde antes de integrar; ningún resultado de esta auditoría sustituye CI.

## 7. Referencias Técnicas y Bibliografía

1. [Plan DSP-04](../01_implementation_plans/plan_dsp_04_dezippering.md).
2. [Especificación DSP-04](../03_technical_specifications/dsp_04_dezippering.md).
3. [PR ARCH-21](https://github.com/Nicolas11Leon/Tunner/pull/864).
