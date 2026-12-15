# DOC-QA-2026-05 — Análisis estático estricto

- Estado: Review
- Fecha de creación: 2026-12-15
- Última modificación: 2026-12-15
- Fase: Global
- Autor: Equipo Tunner

## 1. Resumen ejecutivo
El análisis de CI debe detectar también los avisos de reglas de tipos, asincronía y recursos.

## 2. Contexto y fundamento
La configuración ya activa comprobaciones de tipos estrictas. La opción de CI que permite avisos informativos reduce la eficacia de esas reglas.

## 3. Especificación funcional
- REQ-01: Tratar las incidencias informativas y advertencias como errores de CI.
- REQ-02: Detectar esperas y usos asíncronos incorrectos con reglas del analizador.
- Las excepciones justificadas se documentan localmente.

## 4. Diseño técnico
### 4.1 Dominio
No cambia código de ejecución.
### 4.2 Infraestructura
La configuración de Dart y el paso de análisis de GitHub Actions comparten las mismas reglas.
### 4.3 Presentación
Sin cambios visuales.

## 5. Rendimiento
El coste se limita al análisis estático en CI.

## 6. Validación
Ejecutar flutter analyze y comprobar que CI use incidencias informativas fatales.

## 7. Referencias
Documentación de reglas del analizador de Dart y flutter_lints del proyecto.
