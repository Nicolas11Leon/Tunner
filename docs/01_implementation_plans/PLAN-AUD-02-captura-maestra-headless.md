# Plan de implementación: AUD-02

- **ID del Plan:** PLAN-GLOBAL-AUDIO-2026-AUD02
- **Título de la Implementación:** Respetar el servicio de captura inyectado
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; se restaura el contrato existente sin alterar arquitectura ni dependencias.
- **Documento Funcional Base:** [Captura maestra headless](../03_technical_specifications/AUD-02_captura_maestra_headless.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Evitar que MCP headless anuncie una captura o archivo inexistente conservando la implementación de captura inyectada.

### 1.2 Límites del Alcance

- **Incluido:** matriz de audio, integración MCP headless, pruebas de regresión y documentación.
- **Excluido:** cambios al motor DSP, formato WAV, selección de dispositivos y arquitectura.

## 2. Análisis de Dependencias y Tecnologías

Se usan las versiones de Dart, Flutter y dependencias fijadas por el repositorio; no se añade dependencia ni FFI. Se conserva el tap nativo para el servicio de archivo existente. El cambio no añade trabajo al bucle de audio.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Capa de Dominio

- [x] Mantener el contrato existente sin fórmulas o constantes nuevas.

### Paso 2: Capa de Infraestructura / Datos

- [x] Conservar la implementación inyectada y asociar el tap solo al servicio de archivo.
- [x] Verificar que el backend de archivo procesa muestras y produce WAV.

### Paso 3: Capa de Presentación

- [x] Verificar que MCP headless rechaza start y stop sin anunciar archivo.

### Paso 4: Pruebas, Verificación y Limpieza

- [x] Ejecutar análisis y pruebas enfocadas disponibles.
- [x] Documentar límites de pruebas de hardware y rendimiento.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `4ce967ee9e385bec30f0851d17cd65dcb9ed114f`.
- **Mitigación Inmediata:** revertir el commit del cambio.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Servicio inyectado respetado; captura real y tap conservados.
- [ ] Inicio y parada headless informan error sin archivo ficticio.
- [ ] Pruebas relevantes y análisis completados, con limitaciones registradas.
- [ ] Aprobación del mantenedor antes del merge.
