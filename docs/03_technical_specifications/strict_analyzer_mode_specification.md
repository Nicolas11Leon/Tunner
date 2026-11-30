# Especificacion Tecnica: Modo Strict del Analizador Dart y Reglas de Seguridad Estatica

## Metadatos del Documento

- **ID del Documento:** `DOC-DEP-2026-011`
- **Titulo Oficial:** `Endurecimiento del Analizador Estatico Dart en Modo Strict (strict-casts, strict-inference, strict-raw-types, discarded_futures, avoid_dynamic_calls)`
- **Estado:** `Approved`
- **Fecha de Creacion:** `2026-11-29`
- **Ultima Modificacion:** `2026-11-29`
- **Fase Asociada:** `Fase P0 (Red de Seguridad - A2-US-0.11 / Issue #309)`
- **Autor / Revisor Principal:** `Equipo Tunner`

---

## 1. Resumen Ejecutivo (Executive Summary)

Esta especificacion define la configuracion estricta del sistema de tipos y reglas del linter de Dart en `analysis_options.yaml` para eliminar conversiones dinamicas implicitas, inferencias a `dynamic`, tipos genericos crudos sin parametrizacion, llamadas dinamicas sin verificacion de interfaz y futuros descartados silenciosamente en todo el codigo fuente de **Tunner** (`lib/`, `test/`, `bin/`, `scripts/`, `integration_test/`).

---

## 2. Contexto del Problema y Justificacion Tecnica

### 2.1 Planteamiento del Problema
En `DOC-AUDIT-2026-002` (`DEP-02`) se identifico que `analysis_options.yaml` carecia de las banderas `strict-casts`, `strict-inference` y `strict-raw-types` bajo `analyzer: language:`, asi como de las reglas `discarded_futures` y `avoid_dynamic_calls`. Esta ausencia permitia:
1. Downcasts implicitos desde `dynamic` hacia tipos concretos en tiempo de ejecucion, causando fallos no capturados por el compilador ante payloads JSON, XML o ZIP malformados (`SEC-05`, `SEC-08`).
2. Inferencia silenciosa de variables, closures o colecciones a `dynamic` y uso de genericos crudos (`List`, `Map`, `StreamController`, `Completer` sin argumentos de tipo).
3. Invocacion de miembros sobre receptores `dynamic` sin verificacion estatica (`avoid_dynamic_calls`).
4. Invocacion de funciones asincronas desde contextos sincronos sin `await` ni `unawaited(...)` (`discarded_futures`), ocultando excepciones no manejadas en Isolates, servicios de audio y UI.

### 2.2 Fundamento Tecnico del Sistema de Tipos Dart 3
El analizador de Dart 3.11+ permite habilitar verificaciones estrictas de solidez estatica:
- `strict-casts: true`: prohibe casts implicitos de `dynamic` a tipos estaticos no `dynamic`; exige parseo/narrowing explicito (`is`, pattern matching, o conversion controlada).
- `strict-inference: true`: reporta cuando la inferencia de tipos no puede determinar un tipo mas especifico que `dynamic` y exige anotacion explicita o argumentos de tipo.
- `strict-raw-types: true`: prohibe omitir argumentos de tipo en tipos genericos cuando el tipo resultante degradaria a `dynamic` o a su cota superior por defecto.
- `discarded_futures`: exige que toda expresion `Future` invocada en cuerpos sincronos sea explicitamente marcada con `unawaited(...)` (de `dart:async`) o convertida a flujo `async`/`await`.
- `avoid_dynamic_calls`: prohibe acceder a propiedades, metodos, operadores o indexadores sobre expresiones de tipo estatico `dynamic`.

---

## 3. Especificacion Funcional Detallada

### 3.1 Requerimientos
- **REQ-01 (`DEP-02`):** `analysis_options.yaml` debe declarar explicitamente `analyzer: language:` con `strict-casts: true`, `strict-inference: true` y `strict-raw-types: true`.
- **REQ-02 (`DEP-02`):** `analysis_options.yaml` debe activar `discarded_futures: true` y `avoid_dynamic_calls: true` dentro de `linter: rules:`, sin suprimirlos globalmente bajo `analyzer: errors:` con `ignore`.
- **REQ-03:** El comando `flutter analyze` debe finalizar con cero hallazgos (`No issues found!`) en todo el repositorio (`lib/`, `test/`, `bin/`, `scripts/`, `integration_test/`).
- **REQ-04:** Los bloques `catch (_)` que se encuentren durante la remediacion deben evaluarse para preservar trazabilidad de errores en capas de infraestructura/presentacion cuando aporten diagnostico real sin introducir ruido en flujos puramente de validacion controlada.
- **REQ-05:** Una prueba automatizada en `test/core/architecture/a2_us_0_11_strict_analyzer_options_test.dart` debe validar de forma permanente que la configuracion estricta permanece activa en `analysis_options.yaml`.

### 3.2 Criterios de Borde y Restricciones
- No se permite desactivar temporal o globalmente reglas en `analysis_options.yaml` ni insertar `// ignore_for_file:` para evadir la correccion de tipos o futuros.
- Toda remediacion de tipos sobre JSON/mapas dinamicos (`jsonDecode`, respuestas MCP, persistencia local) debe utilizar comprobaciones de tipo seguras (`is Map<String, Object?>`, `is List<Object?>`, helpers tipados) en lugar de casts inseguros cuando exista riesgo de entrada externa malformada.

---

## 4. Diseno Tecnico y Arquitectura de la Solucion

### 4.1 Capa de Dominio (`lib/**/domain/`)
- Tipado estricto de colecciones (`List<T>`, `Map<String, Object?>`), entidades inmutables, constructores `fromMap(Map<String, Object?>)` y parseo defensivo sin dependencias externas.

### 4.2 Capa de Infraestructura / Datos (`lib/**/data/`, `lib/**/infrastructure/`, `lib/mcp/`, `bin/`, `scripts/`)
- Deserializacion JSON/XML/IPC con `Object?` y narrowing explicito antes de acceder a campos o indices.
- Encapsulacion explicita con `unawaited(...)` de `dart:async` en callbacks sincronos de despacho o limpieza de recursos donde la arquitectura no permita `await`.

### 4.3 Capa de Presentacion y Pruebas (`lib/**/presentation/`, `test/`, `integration_test/`)
- Callbacks de UI (`onPressed`, `VoidCallback`, `initState`, `dispose`) usando `unawaited(...)` para acciones fire-and-forget debidamente protegidas.
- Fakes, mocks, fixtures JSON y comparadores en `test/` y `integration_test/` tipados con precision evitando `dynamic`.

---

## 5. Criterios de Rendimiento y Calidad

- **Impacto en tiempo de ejecucion:** nulo o positivo al evitar lookups dinamicos (`avoid_dynamic_calls`) que impiden optimizaciones AOT.
- **Formato:** todos los archivos `.dart` modificados deben pasar `dart format --output=none --set-exit-if-changed`.

---

## 6. Plan de Pruebas y Validacion (QA)

- [x] `test/core/architecture/a2_us_0_11_strict_analyzer_options_test.dart` verifica `analysis_options.yaml`.
- [x] `flutter analyze` reporta `No issues found!`.
- [x] `flutter test --no-pub test/core/architecture/ test/core/ci/` (30/30) y suites representativas de `test/app/`, `test/core/`, `test/mcp/` y `test/features/` (706/706) en verde.
- [ ] Pipeline CI completo en verde tras apertura de PR hacia `qa`.

---

## 7. Referencias Tecnicas y Bibliografia

1. *Dart Language: Customizing static analysis (`strict-casts`, `strict-inference`, `strict-raw-types`).*
2. *Dart Linter Rules: `discarded_futures`, `avoid_dynamic_calls`, `unawaited_futures`.*
3. *DOC-AUDIT-2026-002 (Hallazgo DEP-02) y PLAN-GLOBAL-AUDIT2-2026-001.*
