# Plan QA-01: cobertura del controlador de entrada física DJ

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA01-DJ-HARDWARE-2026-035`
- **Título de la Implementación:** Pruebas focalizadas para `DjVmHardwareInputController`
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; tranche de pruebas sin cambio arquitectónico
- **Documento Funcional Base:** [DOC-QA01-2026-035](../03_technical_specifications/qa01_dj_hardware_input_coverage_35.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Aumentar la cobertura de líneas del controlador DJ mediante casos deterministas para las ramas reportadas sin cubrir por CI #1550. La referencia exacta se actualizará cuando esté disponible el LCOV oficial más reciente.

### 1.2 Límites del Alcance

- **Incluido (In-Scope):** Especificación, plan y una suite unitaria focal inferior a 700 líneas.
- **Excluido (Out-of-Scope):** Cambios de comportamiento adicionales, dependencias, arquitectura, documentación de casos de uso para nuevas funciones y ADRs.

La comprobación previa de foco falló de forma reproducible en el test widget. Se incluye corregirla buscando el ancestro `EditableText` y verificar que la tecla no se despacha mientras el campo tiene el foco.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** SDK y paquetes existentes del proyecto; no se añade ninguna dependencia.
- **Riesgo Tecnológico:** No introduce FFI ni código nativo; no ejecuta benchmarks ni cambia el bucle principal de Flutter.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Capa de Dominio

- [x] Reutilizar entidades y acciones existentes sin cambios.

### Paso 2: Capa de Infraestructura / Datos

- [x] Reutilizar doubles en memoria para reproductor y sintetizador.

### Paso 3: Capa de Presentación

- [x] Cubrir foco editable, aprendizaje, mapeo y alternancias de hardware.
- [x] Cubrir loop roll, sampler PCM, automix, cue y delegación de acciones seleccionadas.

### Paso 4: Pruebas, Verificación y Limpieza

- [x] Suite focal actual 9/9, formatter limpio y `flutter analyze --no-pub --no-fatal-infos` completo sin issues.
- [x] LCOV oficial del head corregido CI #1554: `dj_vm_hardware_input_controller.dart` 246/316 → 275/316 (+29); global 73.955/82.886 (89,2250%), +41 netas. CI #1554 y secret scan #578 pasaron todos los checks.
- [x] PR #1035 se integró en `qa` por squash como `67914b9dce40a515a3f3951fb58ba905a5abe70`.
- [x] LCOV post-merge #1555 confirma core 16.668/18.608, features 57.287/64.278, combinado 73.955/82.886 (89,2250%); secret scan #579 pasó. El build macOS post-merge aún está corriendo.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `origin/qa` en `8bb370c7e9cab2c8f1bd7aa13ca8ca960306cc1e` al iniciar la tranche.
- **Mitigación Inmediata:** Retirar únicamente la suite nueva y sus referencias documentales; no hay cambio de producción.

## 5. Criterios de Aceptación

- [x] La suite focal actual pasa 9/9 y el archivo queda bajo 700 líneas.
- [x] `flutter analyze` completo termina sin problemas.
- [x] La PR pasa todos los jobs pre-merge y el escaneo de secretos.
- [x] El LCOV oficial post-merge confirma la cobertura y la documentación refleja esa medida.
