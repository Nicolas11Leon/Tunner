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
- **Excluido (Out-of-Scope):** Cambios de comportamiento, producción, dependencias, arquitectura, documentación de casos de uso para nuevas funciones y ADRs.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** SDK y paquetes existentes del proyecto; no se añade ninguna dependencia.
- **Riesgo Tecnológico:** No introduce FFI ni código nativo; no ejecuta benchmarks ni cambia el bucle principal de Flutter.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Capa de Dominio

- [x] Reutilizar entidades y acciones existentes sin cambios.

### Paso 2: Capa de Infraestructura / Datos

- [x] Reutilizar doubles en memoria para reproductor y sintetizador.

### Paso 3: Capa de Presentación

- [ ] Cubrir foco de teclado, aprendizaje, mapeo y alternancias de hardware.
- [ ] Cubrir loop roll, split cue y delegación de acciones seleccionadas.

### Paso 4: Pruebas, Verificación y Limpieza

- [ ] Ejecutar suite focal, formatter y `flutter analyze`.
- [ ] Comparar cobertura focal del archivo con LCOV previo y validar CI completo.
- [ ] Registrar resultado oficial y cerrar el plan al completar CI.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `origin/qa` en `8bb370c7e9cab2c8f1bd7aa13ca8ca960306cc1e` al iniciar la tranche.
- **Mitigación Inmediata:** Retirar únicamente la suite nueva y sus referencias documentales; no hay cambio de producción.

## 5. Criterios de Aceptación

- [ ] La suite focal pasa y el archivo queda bajo 700 líneas.
- [ ] `flutter analyze` termina sin problemas.
- [ ] La nueva PR pasa todos los jobs y el escaneo de secretos.
- [ ] El LCOV oficial confirma la cobertura obtenida y la documentación refleja esa medida.
