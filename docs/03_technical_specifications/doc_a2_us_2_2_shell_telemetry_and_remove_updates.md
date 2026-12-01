# Documentación Técnica: A2-US-2.2 Telemetría real del shell y retiro de Comprobar Actualizaciones

- **ID del Documento:** DOC-SHELL-2026-US22
- **Título Oficial:** Telemetría real del shell y retiro de Comprobar Actualizaciones
- **Estado:** Approved
- **Fecha de Creación:** 2026-12-01
- **Última Modificación:** 2026-12-01
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Equipo de Arquitectura Tunner Studio

## 1. Resumen Ejecutivo (Executive Summary)

La presente especificación aborda la resolución de la incidencia #326 ("UI-09"), eliminando cualquier simulación o marcador estático de telemetría en el shell de la aplicación de escritorio y garantizando la eliminación definitiva de mecanismos de actualización remota, alineando la plataforma con la filosofía 100% offline-first del proyecto.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Previamente, el componente `StudioDesktopAppShell` mostraba de forma estática el texto `MOTOR DSP EN LÍNEA` junto con un valor de latencia hardcodeado (`BUFFER: 256 • LATENCIA: 5.3 ms`) independientemente del estado real de la matriz de audio. Asimismo, incluía una opción de menú para comprobar actualizaciones por red, incompatible con la arquitectura offline-first.

### 2.2 Fundamento Teórico / Físico / Musical
La latencia acústica se calcula determinísticamente a partir de los parámetros reales del búfer y la frecuencia de muestreo de la matriz de dispositivos:
$$\text{Latencia (ms)} = \frac{\text{bufferSize}}{\text{sampleRate}} \times 1000$$
Cuando el motor de audio o la matriz no se encuentran activos o operativos, el shell debe reflejar fehacientemente dicho estado desenergizado o en espera, sin mostrar latencias ficticias.

## 3. Especificación Funcional Detallada

- **REQ-01:** El indicador LED y la etiqueta de estado del motor DSP en `StudioDesktopAppShell` deben reflejar el estado real proporcionado por `isAudioEngineActive` y el servicio de matriz de audio.
- **REQ-02:** El menú superior de Tunner no debe contener referencias a comprobación de actualizaciones remotas.
- **REQ-03:** Ante estados de inactividad o fallback sin hardware válido, se debe indicar explícitamente el estado de espera sin falsear mediciones de latencia.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
Se consumen las entidades puras `AudioDeviceMatrixEntity` y contratos `IStudioAudioDeviceMatrixPort`.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
`StudioAudioDeviceMatrixService` provee notificaciones reactivas mediante `StudioPureNotifierMixin`.

### 4.3 Capa de Presentación (Presentation Layer)
`MainAppShell` escucha los cambios de la matriz y alimenta a `StudioDesktopAppShell` con los datos reales de latencia y estado de activación.

## 5. Criterios de Rendimiento y Benchmarking

- Latencia de actualización de UI acoplada al ciclo de notificaciones del servicio de matriz sin sondeos en bucle (zero busy-waiting).
- Cero consumo de red (arquitectura estricta offline-first).

## 6. Plan de Pruebas y Validación (QA)

- Pruebas unitarias de regresión verificando la ausencia de elementos de actualización y la correcta propagación del estado de la matriz al shell.
