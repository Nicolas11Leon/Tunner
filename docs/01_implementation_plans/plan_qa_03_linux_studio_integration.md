# Plan de integración de los módulos de estudio en Linux

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-QA-2026-03`
- **Título de la Implementación:** Flujos de DJ, afinación y partituras en Linux bajo Xvfb
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A. Se reutilizan el runner Linux y las interfaces de inyección existentes.
- **Documento Funcional Base:** [Especificación de la cobertura Linux](../03_technical_specifications/qa_03_linux_studio_integration.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Verificar desde la interfaz de Flutter que el mezclador DJ envía acciones al reproductor, que una señal PCM llega al indicador del afinador y que una partitura importada puede editarse y restaurarse.

### 1.2 Límites del Alcance

- Incluido: tres escenarios de integración, datos sintéticos y ejecución por el trabajo Linux/Xvfb existente.
- Excluido: cambios en código de producción, dispositivos físicos, audio de salida, benchmarks y pruebas de OMR.

## 2. Análisis de Dependencias y Tecnologías

El trabajo existente usa Flutter estable 3.41.9, el paquete `integration_test` del SDK y Xvfb. Se conservan las versiones fijadas. Los escenarios usan el reproductor DJ en memoria, el puerto de captura PCM y el importador MusicXML. No se añaden dependencias, complejidad de FFI ni trabajo a la aplicación publicada.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Capa de Dominio

- [x] Fijar señal La4 y partitura mínima con notas y tempo esperados.
- [x] Definir oráculos de reproducción, ganancia, afinación y edición.

### Paso 2: Capa de Infraestructura / Datos

- [x] Inyectar muestras mediante el puerto de captura y sustituir el reproductor DJ y el sintetizador por implementaciones en memoria.
- [x] Inyectar el selector de archivos para enviar MusicXML local al importador real.

### Paso 3: Capa de Presentación

- [x] Interactuar con los controles reales de transporte, mezcla, micrófono, importación y edición.
- [x] Acotar las esperas de interfaz y liberar las capturas y reproductores.

### Paso 4: Pruebas, Verificación y Limpieza

- [x] Ejecutar análisis, formato y el archivo de integración bajo Xvfb.
- [x] Confirmar que el patrón del trabajo de CI incluye el escenario.
- [ ] Verificar CI en el PR antes de integrar en `qa`.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `a3098801575439cc560c60aecbe2b006ae8c9517`.
- **Mitigación Inmediata:** Revertir el único PR de cobertura si introduce un bloqueo del runner Linux.

## 5. Criterios de Aceptación

- [x] Los tres escenarios reproducen acciones de usuario y verifican cambios observables de interfaz o efectos en los puertos.
- [x] Las fixtures y los servicios de prueba funcionan sin dispositivos de audio ni red.
- [x] El análisis y la integración Linux pasan. Ningún archivo fuente modificado supera 700 líneas.
- [x] La documentación registra el alcance y los comandos para repetir la comprobación.
