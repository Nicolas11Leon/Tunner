# Especificación técnica: aislamiento AOT de la matriz de audio

- **ID del Documento:** DOC-MCP-2026-AUD01
- **Título Oficial:** Inyección explícita del motor nativo en la matriz de audio
- **Estado:** Review
- **Fecha de Creación:** 2026-12-10
- **Última Modificación:** 2026-12-10
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Codex / mantenedor

## 1. Resumen Ejecutivo

El servidor MCP necesita compilarse con Dart sin importar bibliotecas gráficas de Flutter. La matriz de audio recibirá explícitamente el motor FFI desde la raíz de composición gráfica.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
La comprobación de tipo del motor gráfico introduce transitivamente audioplayers y dart:ui en el grafo del ejecutable headless.

### 2.2 Fundamento Teórico / Físico / Musical
La dependencia transitiva se resuelve en compilación incluso cuando la rama no se ejecuta; no cambia ningún algoritmo acústico.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** El binario MCP AOT compila sin dart:ui y completa initialize, tools/list y EOF.
- **REQ-02:** La matriz gráfica conserva la sincronización de DSP y dispositivos con el motor nativo inyectado.

### 3.2 Casos de Borde y Condiciones de Error
Sin motor nativo, la matriz conserva su comportamiento en memoria. Un motor gráfico personalizado solo se conecta cuando expone explícitamente su motor FFI.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio (Domain Layer)
Sin cambios en los contratos musicales.

### 4.2 Capa de Infraestructura / Datos (Data Layer)
La matriz usa únicamente el motor FFI suministrado; la composición de la aplicación conoce el adaptador gráfico.

### 4.3 Capa de Presentación (Presentation Layer)
Sin cambios visuales.

## 5. Criterios de Rendimiento y Benchmarking
Sin bucles ni operaciones adicionales en tiempo real; no se alteran las metas de latencia o memoria.

## 6. Plan de Pruebas y Validación (QA)
- Compilar el binario AOT y ejecutar la suite E2E fuera de proceso.
- Ejecutar las pruebas de integración de matriz y motor nativo.
- Comprobar análisis y pruebas de la raíz de composición.

## 7. Referencias Técnicas y Bibliografía
- Auditoría QA local del 2026-12-10, hallazgo AUD-01.
- ADR de servidor MCP headless 0178.
