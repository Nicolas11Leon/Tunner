# Especificación técnica: cobertura de acciones del catálogo de comandos

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-30`
- **Título Oficial:** Validación de acciones de la paleta universal de comandos
- **Estado:** `Draft`
- **Fecha de Creación:** `2026-12-16`
- **Última Modificación:** `2026-12-16`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

Esta tranche agrega pruebas de comportamiento para las acciones ejecutables que ofrece la paleta universal de comandos. Las pruebas comprobarán que los comandos visibles producen las transiciones esperadas en transporte, tempo, grabación, navegación, calibración, persistencia y acciones de interfaz, e incluirán el manejo de error al guardar.

La implementación no cambia el producto ni el motor de audio. Su objetivo es elevar la cobertura útil de `StudioCommandCatalogBuilder` sin simular los resultados que las acciones deberían producir.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El LCOV consolidado de CI para `qa` en el commit `d025eb54cab9d34380cc68602ad8cc18f73b0629` deja `studio_command_catalog_builder.dart` con 74/142 líneas cubiertas (52,1%). La suite actual comprueba algunos comandos de calibración, la carga de una partitura y la apertura del tutor armónico; numerosas acciones declaradas aún no se ejecutan.

### 2.2 Fundamento Teórico / Físico / Musical

No se añaden algoritmos musicales ni constantes de DSP. Las pruebas validan las transiciones de estado iniciadas por comandos explícitos y el despacho de callbacks existentes.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Las acciones de transporte y práctica delegan en la operación correspondiente del `TunerViewModel`.
- **REQ-02:** Los comandos de BPM incrementan o decrementan un BPM y conservan los límites que aplica el ViewModel.
- **REQ-03:** La acción de grabación inicia o detiene la toma según el estado actual.
- **REQ-04:** Los comandos de navegación notifican el índice de pestaña solicitado.
- **REQ-05:** Los comandos A4 aplican las referencias de 432, 440 y 442 Hz.
- **REQ-06:** El comando de guardado informa el resultado correcto y muestra feedback de error si la persistencia falla.
- **REQ-07:** Las acciones de interfaz sin dependencias de hardware invocan el callback recibido al construir el catálogo.
- **REQ-08:** El comando Tap Tempo abre el modal esperado y permite cerrarlo.

### 3.2 Casos de Borde y Condiciones de Error

- El BPM no debe superar ni bajar los límites definidos por el ViewModel.
- El comando de grabación debe cubrir ambos estados iniciales.
- El guardado exitoso y el fallido deben emitir mensajes distintos en el `ScaffoldMessenger`.
- Los comandos de navegación deben conservar el índice especificado, incluidos los extremos del catálogo.
- Las rutas que requieren dispositivos reales o modales de funciones no relacionadas quedan fuera si no pueden aislarse sin sustituir el comportamiento bajo prueba.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)

No se modifica el dominio. Las pruebas observan las APIs públicas del `TunerViewModel`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)

Se usan los fakes de audio y pitch existentes en las pruebas de navegación. El caso de persistencia fallida usa el mecanismo público de inyección disponible; no accede al filesystem del usuario ni a hardware.

### 4.3 Capa de Presentación (Presentation Layer)

Las pruebas construyen el catálogo dentro de un `MaterialApp` con `Scaffold`, ejecutan `CommandItem.onSelect` y verifican tanto el estado como el feedback visible.

## 5. Criterios de Rendimiento y Benchmarking

No se modifica el procesamiento de audio ni se añade trabajo de producción. No se introducen esperas activas; las acciones asíncronas se completan mediante el scheduler de pruebas.

## 6. Plan de Pruebas y Validación (QA)

- [x] Probar los callbacks de transporte, práctica, BPM, navegación e interfaz con cambios de estado observables.
- [x] Verificar apertura y cierre del modal Tap Tempo desde el comando.
- [x] Cubrir ambas ramas de grabación y éxito/error de persistencia.
- [x] Suite nueva 4/4 y suite existente de paleta 2/2; analyzer limpio, formato limpio y 214 LOC.
- [x] LCOV focal comparable: 70/140 antes → 99/140 después (+29 líneas; 50,00% → 70,71%).
- [x] LCOV consolidado oficial CI #1030: `core/` 16.668/18.608 (89,5744%), `features/` 57.005/64.278 (88,6851%) y combinado 73.673/82.886 (88,8847%). Ganancia neta +31; restan 925 líneas cubiertas para 90%. `studio_command_catalog_builder.dart` 100/140.
- [ ] Confirmar LCOV post-merge y actualizar el estado de esta tranche.

## 7. Referencias Técnicas y Bibliografía

1. `lib/features/navigation/presentation/studio_command_catalog_builder.dart`
2. `lib/features/navigation/presentation/pro_command_palette_modal.dart`
3. `test/features/navigation/us_ux_10_universal_command_palette_test.dart`
4. LCOV oficial de CI post-merge #1538.
