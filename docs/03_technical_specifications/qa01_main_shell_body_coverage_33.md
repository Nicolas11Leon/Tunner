# Especificación técnica: Cobertura QA-01 de `MainShellBody`

## Metadatos del Documento

- **ID del Documento:** `DOC-QA01-2026-033`
- **Título Oficial:** Cobertura de rutas de presentación de `MainShellBody`
- **Estado:** Draft
- **Fecha de Creación:** 2026-12-16
- **Última Modificación:** 2026-12-16
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / Mantenedor Tunner

## 1. Resumen Ejecutivo

Este documento especifica pruebas de comportamiento para las ramas aún no ejecutadas de `MainShellBody`, el ensamblador de presentación que selecciona layouts compactos y de escritorio y conecta acciones de navegación, workspace y estado del shell.

El objetivo es elevar cobertura ejecutando acciones observables a través de `MainAppShell` y sus widgets reales. No se alterará el comportamiento de producto ni se incluirán líneas artificiales o exclusiones LCOV.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

El reporte LCOV de QA-01 identifica `main_shell_body.dart` como un archivo de alto impacto con rutas de layout y callbacks sin cobertura. Una regresión en estas ramas puede afectar navegación entre herramientas, guardado de workspace, grabación y acceso a utilidades.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica: el componente coordina presentación y navegación y no realiza cálculo DSP ni transformación musical.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** La prueba debe construir el shell con dependencias deterministas y recorrer las variantes compacta y escritorio mediante interacciones de usuario.
- **REQ-02:** Las acciones verificadas deben producir un resultado observable en UI, estado de navegación o servicio inyectado.
- **REQ-03:** El lote debe mantener cada archivo de prueba por debajo de 700 líneas y no modificar contratos de producción.

### 3.2 Casos de Borde y Condiciones de Error

- Navegación a índices válidos y retorno al inicio.
- Guardado exitoso del workspace con feedback visible; el controlador de grabación registra y absorbe errores de persistencia antes de que lleguen al callback del shell.
- Mostrar y cerrar el drawer de terminal en ambos layouts si el harness permite invocar su acción pública.
- Controlar el tamaño de ventana para evitar depender del viewport del host.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Sin cambios. Las pruebas inyectan un `TunerViewModel` y servicios de audio/persistencia falsos con contratos existentes.

### 4.2 Capa de Infraestructura / Datos

Sin cambios. Los servicios falsos evitan acceso a dispositivos, red o almacenamiento externo y permiten verificar el resultado del guardado.

### 4.3 Capa de Presentación

Las pruebas ejercitan `MainAppShell`, que compone `MainShellBody`, con dimensiones controladas para activar cada layout. Se verifican controles y efectos visibles en vez de inspeccionar detalles privados del widget.

## 5. Criterios de Rendimiento y Benchmarking

No introduce trabajo en tiempo de ejecución ni modifica el ciclo de renderizado. Las pruebas widget deben usar `pump` determinista y no temporizadores de espera activa.

## 6. Plan de Pruebas y Validación (QA)

- [x] Suite focal `main_app_shell_test.dart`: 9/9 pruebas; la medición aislada reproduce 197/290 líneas base y cubre 210/290 tras el lote (+13 líneas).
- [ ] Confirmar que las pruebas relevantes pasan en CI y revisar cualquier fallo hasta corregir su causa.
- [ ] Revisar LCOV fusionado de `lib/core/` y `lib/features/` en CI y comparar delta oficial por archivo.
- [x] Análisis estático limpio, formato estable, `git diff --check` limpio y archivo de test en 386 líneas (<700).

## 7. Referencias Técnicas y Bibliografía

1. `docs/03_technical_specifications/qa01_lcov_core_features_coverage.md`
2. `docs/05_implementation_plans/PLAN_QA_01_coverage_90_percent.md`
