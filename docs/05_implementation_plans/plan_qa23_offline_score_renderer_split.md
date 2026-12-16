# Plan de implementación QA-23: modularización de renderer WAV offline

## Metadatos del Plan

- **ID del Plan:** PLAN-GLOBAL-QA23-2026
- **Título de la Implementación:** Extraer responsabilidades de OfflineScoreWavRenderer
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0296](../04_adrs/0296_offline_score_renderer_parts.md)
- **Documento Funcional Base:** [DOC-AUDIO-2026-23](../03_technical_specifications/qa23_offline_score_wav_renderer_specification.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Reducir el renderer de 1227 LOC a una fachada y partes de responsabilidad única, cada una bajo 700 LOC, sin alterar firmas públicas, PCM, WAV ni MIDI.

### 1.2 Límites del Alcance (Scope Boundaries)

- **Incluido:** extracción/temporización de eventos, render mono/adaptadores de motores, sesiones/buffers estéreo, serialización WAV y constantes de render documentadas.
- **Excluido:** cambios acústicos, formato de archivo, estructura de eventos MIDI, cambios de DSP o nuevas dependencias.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** usar Dart/Flutter estables fijados por el repositorio; sin actualizar paquetes.
- **Riesgo Tecnológico:** no añade FFI ni plugins; cambios solo en biblioteca Dart pura. Riesgo principal: conservar miembros estáticos y el estado del oscilador inyectado.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Capa de Dominio

- [x] Mantener façade, constructor y estáticos públicos con delegación equivalente.
- [x] Extraer operaciones a partes privadas de la misma biblioteca.
- [x] Registrar unidades de los valores existentes sin alterar cálculos.

### Paso 2: Capa de Infraestructura / Datos

- [x] Mantener llamadas de bloques al servicio de sesión y delegación a `CanonicalWavCodec`.
- [x] Preservar `try/finally` para liberar sesiones.

### Paso 3: Capa de Presentación

- [x] No aplica: sin cambio de UI.

### Paso 4: Pruebas, Verificación y Limpieza

- [x] Agregar regresión de PCM y codificación WAV: longitud, muestras de referencia, pico, header RIFF/WAVE, sample rate y frame count decodificados.
- [ ] Ejecutar formato, análisis, pruebas dirigidas y límite de LOC.
- [ ] Revisar CI completo para `qa`.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `a49a6e7d` (base `qa`).
- **Mitigación Inmediata:** revertir el commit de modularización; no hay migraciones ni cambios persistentes.

## 5. Criterios de Aceptación (Definition of Done)

- [ ] Fachada conserva constructor y API estática/de instancia.
- [ ] Fuentes Dart modificadas bajo 700 LOC.
- [ ] Pruebas confirman PCM/WAV equivalente en casos anteriores.
- [ ] Análisis y CI verdes; ADR y documentación actualizados.
