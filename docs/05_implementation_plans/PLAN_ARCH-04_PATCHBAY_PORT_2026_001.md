# Plan de implementación: cerrar deuda obsoleta del patchbay

## Metadatos del Plan

- **ID del Plan:** `PLAN-Global-ARCH-04-2026-001`
- **Título de la Implementación:** Verificación del puerto de audio del patchbay
- **Fase del Proyecto:** `Global`
- **Estado:** `En Progreso`
- **ADR Relacionado:** [ADR: puerto de audio para el patchbay](../04_adrs/arch_04_patchbay_port.md)
- **Documento Funcional Base:** [Especificación técnica del puerto](../03_technical_specifications/arch_04_patchbay_port.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Validar la abstracción `IPatchbayAudioSink` ya integrada en el dominio y retirar únicamente las excepciones del grafo que sigan atribuyendo al servicio dependencias directas que ya no existen.

### 1.2 Límites del Alcance

- **Incluido:** validar el contrato y su inyección; retirar entradas obsoletas del allowlist; actualizar estado de ADR y especificación.
- **Excluido:** cambiar el comportamiento del patchbay, el adaptador de audio o las dependencias de la matriz de canales.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de Librerías / SDKs:** sin cambios de dependencias.
- **Riesgo Tecnológico:** no añade FFI, temporizadores ni trabajo al callback. El cambio reduce excepciones del análisis estático.

## 3. Plan Paso a Paso de Ejecución

1. Confirmar que `StudioPatchbayRoutingService` recibe `IPatchbayAudioSink` y solo importa contratos/modelos de dominio.
2. Ejecutar la suite de import graph y demostrar que las tres dependencias registradas para el servicio están ausentes.
3. Eliminar únicamente esas entradas del allowlist y registrar la decisión ya implementada en la documentación canónica.
4. Ejecutar pruebas de arquitectura y regresión de patchbay.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `qa` actualizado utilizado como base de esta rama.
- **Mitigación Inmediata:** revertir el commit si el grafo encuentra alguna dependencia directa no resuelta.

## 5. Criterios de Aceptación

- [x] El servicio depende de `IPatchbayAudioSink` sin importar adaptadores de infraestructura/datos.
- [x] El allowlist deja de contener las violaciones ya resueltas.
- [x] Pruebas de arquitectura y patchbay pasan.
- [x] ADR y especificación reflejan la implementación integrada.
