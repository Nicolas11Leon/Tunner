# Plan de implementación: cobertura de acciones de TunerScreen

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-QA01-2026-08`
- **Título de la Implementación:** Cobertura de integración de acciones y rutas de TunerScreen
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no hay decisiones arquitectónicas ni dependencias nuevas
- **Documento Funcional Base:** [Especificación técnica](../03_technical_specifications/qa01_tuner_screen_coverage_08.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Aumentar la cobertura de líneas de `lib/features/tuner/presentation/tuner_screen.dart` a través de interacciones de widget reproducibles y de bajo acoplamiento. El punto de partida del LCOV CI #1525 es 482/573 líneas ejecutadas (84,12%), con 91 líneas pendientes.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido:** pruebas de callbacks de herramientas y workspaces, estados de sesión condicionales, corrección de la cabecera de calibración que desbordaba 18 px, y actualización de este plan maestro.
- **Excluido:** cambios de lógica de producción salvo que una prueba descubra un defecto observable; audio físico, refactors de arquitectura y dependencias nuevas.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** versiones fijadas por el proyecto; no se añaden paquetes.
- **Riesgo Tecnológico:** no introduce FFI ni afecta el bucle de audio; son pruebas Flutter de widget.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Inspección y preparación
- [x] Leer AGENTS.md, las plantillas canónicas y las suites existentes de TunerScreen.
- [x] Registrar línea base de cobertura combinada CI #1525: `core/` + `features/` = 73.464/82.884 (88,6347%); faltan 1.132 líneas para 90%.
- [x] Mapear los callbacks al toolbar, menú DSP y tarjetas de workspace; no duplicar aserciones internas de los modales.

### Paso 2: Pruebas de presentación
- [x] Añadir una suite de widget de 209 LOC organizada por toolbar, menú DSP, banner de captura y workspaces.
- [x] Cubrir las seis opciones del menú DSP y los callbacks de Composition/Production sin hardware.
- [x] Mantener la suite sin aserciones sobre estado privado.
- [x] Prevenir la regresión del overflow de 18 px en la cabecera del modal de calibración; el título usa el ancho flexible y ellipsis.

### Paso 3: Verificación y limpieza
- [x] Suite focal 4/4 y regresiones relacionadas 14/14 aprobadas; `flutter analyze --no-pub` limpio, `dart format` aplicado y `git diff --check` limpio.
- [ ] Revisar LCOV focal y comparar con CI #1525 mediante unión de líneas ejecutadas.
- [ ] No atribuir el LCOV local focal a la cobertura global de CI.

### Paso 4: Integración
- [ ] Abrir un único PR a `qa` y revisar cada job fallido antes de cualquier reintento.
- [ ] Corregir fallos reproducibles y esperar todos los checks requeridos en verde.
- [ ] Integrar el PR y registrar el LCOV consolidado del artefacto de CI.
- [ ] Mantener abierta la issue #810 hasta llegar al umbral combinado de 90%.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** rama creada desde `qa` en `3f2d7d8f`.
- **Mitigación Inmediata:** retirar la suite y documentos de esta tranche; no se cambia la lógica de producción como parte del alcance previsto.

## 5. Criterios de Aceptación

- [ ] Cambios dentro de las reglas de AGENTS.md y límite de 700 LOC por archivo nuevo.
- [ ] Pruebas focales y análisis estático aprobados.
- [ ] CI completa del PR en verde y LCOV integrado actualizado.
- [ ] PR integrado en `qa`; #810 sigue abierta si el 90% no se alcanza.
