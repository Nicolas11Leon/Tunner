# Plan UX-11: tooltips con atajos en herramientas

## Metadatos del Plan

- **ID del Plan:** `PLAN-4-UX-2026-809`
- **Título de la Implementación:** Mostrar atajos de teclado en controles de herramientas
- **Fase del Proyecto:** Fase 4
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; se reutilizan atajos existentes
- **Documento Funcional Base:** [Especificación UX-11](../03_technical_specifications/ux11_shortcut_tooltips.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Mostrar el atajo real al pasar o enfocar pestañas de espacio de trabajo y los controles Play, Grabar, Tap Tempo, Afinador, buscador y guía del Quick Action Dock.

### 1.2 Límites del Alcance

- **Incluido:** tooltips en las pestañas desktop/móvil y controles con atajos ya registrados; pruebas de widget y documentación.
- **Excluido:** crear nuevos atajos, cambiar su comportamiento o asignar teclas a herramientas fijadas dinámicamente.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones:** Flutter estable y Dart `^3.11.5` del repositorio; sin nuevas dependencias.
- **Riesgo tecnológico:** No introduce FFI ni cambia el hilo de UI. Reutiliza `StudioWorkspaceTabSpec.windowShortcut` y `MainShellShortcuts`.

## 3. Plan Paso a Paso de Ejecución

1. Reutilizar etiquetas de atajo existentes para pestañas y controles del dock.
2. Añadir tooltips accesibles a los controles personalizados que no usan `IconButton`.
3. Probar los textos expuestos y los atajos mediante pruebas de widget.
4. Ejecutar formato, análisis y pruebas focalizadas; CI validará la suite completa.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** base `5b518f58`.
- **Mitigación:** revertir el commit UX-11; los atajos y acciones existentes siguen operando sin tooltips.

## 5. Criterios de Aceptación

- Los tooltips muestran solo atajos registrados y no anuncian teclas nuevas.
- Las preferencias y acciones existentes permanecen intactas.
- El análisis y las pruebas focalizadas pasan; CI completo queda verde.
