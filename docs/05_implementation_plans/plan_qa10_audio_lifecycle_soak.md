# Plan QA-10: Soak de grabación y análisis

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-QA10-2026-010`
- **Título de la Implementación:** Soak test de estado de grabación, cambios de toma y análisis
- **Fase del Proyecto:** `Global`
- **Estado:** `En Progreso`
- **ADR Relacionado:** `N/A` — solo agrega harness de test; no cambia arquitectura.
- **Documento Funcional Base:** [Especificación QA-10](../03_technical_specifications/qa10_audio_lifecycle_soak_specification.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Ejecutar una sesión controlada de al menos 30 minutos que combine grabación, ingestión de muestras, alternancia de tomas multipista y análisis WAV repetido, detectando crecimiento anormal de memoria y recursos que no se liberen.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido (In-Scope):** test opt-in de host, muestra de RSS, límites de buffers, ciclo de vida de timer y del servicio simulado.
- **Excluido (Out-of-Scope):** pruebas con micrófono físico, hardware de audio del SO, visualización y batería móvil.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** solo dependencias existentes de Flutter/Dart y `dart:io`.
- **Riesgo Tecnológico:** no introduce paquetes, FFI o código de producción. RSS es una medición del host y puede variar entre SO; el modo completo se documentará con su plataforma de ejecución.

## 3. Plan Paso a Paso de Ejecución (Step-by-Step Roadmap)

### Paso 1: Capa de Dominio (Modelos Matemáticos y Entidades Puras)

- [x] Reutilizar toma multipista y analizador offline sin modificar contratos.

### Paso 2: Capa de Infraestructura / Datos (Servicios y Hardware)

- [x] Añadir un recorder in-memory medible para inicios, paradas, eventos y handles.
- [x] Mantener el harness libre de hardware y con cadencias que ceden el event loop.

### Paso 3: Capa de Presentación (ViewModels y UI Canvas)

- [x] Sin cambios de UI; ejercitar el controlador directamente.

### Paso 4: Pruebas, Verificación y Limpieza

- [x] Validar modo smoke de 2 s y suite estándar sin habilitación.
- [ ] Ejecutar soak de 30 minutos y registrar resultados de RSS.

## 4. Estrategia de Rollback (Plan de Contingencia)

Revertir el archivo de test y la documentación si las métricas RSS no son estables en runners compartidos. No hay cambio de datos ni comportamiento de producción.

- **Punto de Restauración Git:** `4ce967ee` (rama `qa` auditada).
- **Mitigación Inmediata:** deshabilitar la variable `TUNNER_QA10_SOAK`; el test se omite por defecto.

## 5. Criterios de Aceptación (Definition of Done)

- [x] Código de prueba separado de `lib/` y sin nuevos ciclos de espera activa.
- [x] Modo smoke y prueba convencional validados.
- [ ] Soak completo de 30 min ejecutado y resultados documentados.
- [ ] PR independiente a `qa` vinculado al issue #815 y listo para revisión; no cerrará el issue antes de registrar el soak completo.
