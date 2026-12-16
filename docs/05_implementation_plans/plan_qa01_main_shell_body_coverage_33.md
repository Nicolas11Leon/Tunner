# Plan de implementación: Cobertura QA-01 de `MainShellBody`

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-NAVIGATION-2026-033`
- **Título de la Implementación:** Cubrir layouts y acciones de `MainShellBody`
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; no se modifica arquitectura ni comportamiento de producción
- **Documento Funcional Base:** [Especificación QA-01 de MainShellBody](../03_technical_specifications/qa01_main_shell_body_coverage_33.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Agregar pruebas widget de comportamiento para las ramas de `main_shell_body.dart` señaladas como no cubiertas por el LCOV de QA-01, con un delta positivo en la cobertura combinada de `lib/core/` y `lib/features/`.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** Nuevos casos widget, sus fixtures mínimos y esta documentación del tranche.
- **Excluido (Out-of-Scope):** Cambios a producción, dependencias, exclusiones de cobertura, funcionalidades nuevas y cambios al gate global.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** Se usa el Flutter/Dart fijado por el repositorio y los paquetes de prueba ya declarados.
- **Riesgo Tecnológico:** No añade FFI ni dependencias y no afecta el rendimiento de producción; los casos usan servicios deterministas.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio

- [x] Confirmar que no se requieren cambios de dominio.

### Paso 2: Capa de Infraestructura / Datos

- [x] Usar dobles existentes o mínimos para impedir acceso a hardware y persistencia real.

### Paso 3: Capa de Presentación

- [x] Cubrir guardado, navegación y transiciones de grabación mediante los callbacks reales de `MainAppShell`; el error UI del guardado no se alcanza porque el controlador de persistencia absorbe el error.
- [x] Mantener cada archivo de prueba por debajo de 700 líneas.

### Paso 4: Pruebas, Verificación y Limpieza

- [x] Suite focal 9/9, `flutter analyze --no-pub --no-fatal-infos` limpio, formato y control LOC aprobados.
- [ ] Inspeccionar CI y corregir causas reproducibles de fallos.
- [ ] Registrar LCOV oficial del PR y post-merge; el LCOV aislado del test subió de 197/290 a 210/290 (+13).

## 4. Estrategia de Rollback (Plan de Contingencia)

- **Punto de Restauración Git:** `6d41ebaf4a263bc7cb629d01ce3cf52b22145172` (qa antes del tranche).
- **Mitigación Inmediata:** Revertir el commit de pruebas/documentación si causa inestabilidad; no se toca producción.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Pruebas nuevas y suites afectadas pasan.
- [ ] Análisis, formato, diff y límite de tamaño pasan.
- [ ] CI y escaneo de secretos están verdes antes del merge.
- [ ] Se registra la métrica LCOV oficial; el plan QA-01 global y el issue #810 permanecen abiertos hasta alcanzar el 90% combinado.
