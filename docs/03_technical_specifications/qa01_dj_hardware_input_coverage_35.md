# DOC-QA01-2026-035: Cobertura del controlador de entrada física DJ

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-035`
- **Título Oficial:** Cobertura de `DjVmHardwareInputController`
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor del proyecto

## 1. Resumen Ejecutivo

Esta tranche de QA-01 añade pruebas unitarias focalizadas para las rutas del controlador de hardware DJ que aún no ejercitan las suites actuales. El objetivo es medir y mejorar cobertura de líneas sin alterar el comportamiento del producto.

El CI #1550 registró 246 de 316 líneas cubiertas para `dj_vm_hardware_input_controller.dart`, con 70 líneas ejecutables pendientes. El artefacto oficial del head corregido (CI #1554) reportó 275/316 (+29); CI #1554 y secret scan #578 finalizaron con todos sus checks verdes. PR #1035 se integró en `qa` por squash como `67914b9dce40a515a3f3951fb58ba905a5abe70`. El LCOV post-merge #1555 confirma 275/316 y cobertura combinada `core/` 16.668/18.608 + `features/` 57.287/64.278 = 73.955/82.886 (89,2250%); quedan 643 líneas cubiertas para llegar al 90%. Secret scan post-merge #579 pasó; el build macOS de CI #1555 seguía en curso al cerrar esta actualización.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El controlador conecta entradas de teclado y gamepad con el modo de aprendizaje, mapeo de zonas, acciones de decks, sampler, loops, cue monitor y showcase. Las suites funcionales existentes ejercitan algunas acciones de alto nivel, pero el LCOV oficial muestra rutas sin ejecución en validaciones de foco, entradas capturadas, alternancias de hardware, loop roll, split cue y acciones delegadas. Un test widget reprodujo que el atajo del deck se ejecutaba mientras un `TextField` tenía el foco: el nodo primario es un `Focus` descendiente de `EditableText`, no el widget `EditableText` mismo.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica una fórmula DSP nueva. La validación observa transiciones de estado y delegaciones a puertos de audio ya existentes; no modifica procesamiento de señal ni introduce constantes acústicas.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Una entrada de tecla debe ignorarse si el controlador está dispuesto o cualquier editor `EditableText` contiene el foco primario.
- **REQ-02:** En modo aprendizaje, una tecla debe registrarse como entrada capturada sin ejecutar una acción del deck.
- **REQ-03:** La selección de zona y token debe delegar el mapeo y persistirlo mediante el transporte existente.
- **REQ-04:** Las operaciones de loop roll deben guardar y restaurar estado, incluyendo el camino de seek cuando el reproductor no admite regiones nativas.
- **REQ-05:** El generador de split cue debe devolver muestras estéreo intercaladas según la matriz existente y respetar decks marcados para cue.
- **REQ-06:** Las acciones que requieren sincronizar transporte, cue, pitch o sampler deben invocar los puertos existentes y mantener el estado observable del view model.

### 3.2 Casos de Borde y Condiciones de Error

- Eventos que no son `KeyDownEvent`, foco editable y controlador dispuesto.
- Entradas sin acción asignada y entradas con zona seleccionada.
- Loop roll duplicado, deck sin duración y finalización sin snapshot.
- Split cue no compatible o sin decks en cue.
- Notificaciones y persistencia omitidas después de `dispose`.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

Se usan `DjAction`, `DjDeckEntity`, `DjSkinZoneEntity`, `DjSamplerPadType` y `DjSplitCueMatrix` existentes. No se cambia el dominio.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Las pruebas inyectarán los reproductores y sintetizadores en memoria ya disponibles. No se agregan dependencias, canales, servicios ni cambios en puertos de audio.

### 4.3 Capa de Presentación (Presentation Layer)

Las pruebas conducirán el `DjConsoleViewModel` y sus delegados mediante API pública, verificando efectos observables y ramas del `DjVmHardwareInputController`. La corrección de producción inspecciona el ancestro `EditableText` del foco primario para evitar que los atajos intercepten texto del usuario.

## 5. Criterios de Rendimiento y Benchmarking

- Sin cambios en rutas de tiempo real ni nuevos buffers de producción.
- La suite focal debe completar de forma determinista, cancelando timers y disponiendo el view model al terminar.
- La mejora se reportará con LCOV del CI, no se inferirá del número de asserts.

## 6. Plan de Pruebas y Validación (QA)

- [x] Cubrir teclado, modo aprendizaje, mapeo, loop roll, sampler PCM, automix, cue y acciones delegadas.
- [x] Verificar que el atajo no se dispara mientras un `TextField` tiene el foco y corregir la búsqueda del ancestro `EditableText`.
- [x] Mantener el archivo de prueba por debajo de 700 líneas.
- [x] Ejecutar la suite focal (9/9) y `flutter analyze --no-pub --no-fatal-infos` completo sin issues.
- [x] Revisar LCOV del head corregido y todos los checks pre-merge: CI #1554 y secret scan #578 verdes.
- [x] Registrar resultado post-merge #1555: controlador 275/316; combinado 73.955/82.886 (89,2250%).

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/dj_console/presentation/controllers/dj_vm_hardware_input_controller.dart`
2. `lib/features/dj_console/presentation/controllers/dj_vm_context.dart`
3. `docs/03_technical_specifications/qa01_lcov_core_features_coverage.md`
