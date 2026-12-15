# Plan QA-12: matriz de compilación

- **ID:** PLAN-GLOBAL-QA12-2026-01
- **Fase:** Global
- **Estado:** En Progreso
- **ADR:** N/A
- **Documento:** [Especificación](../03_technical_specifications/qa12_platform_build_matrix.md)

## 1. Alcance
Extender la compilación release de escritorio a Windows y macOS y mantener las rutas existentes de Linux y Android.

## 2. Dependencias
Flutter fijado por CI; herramientas nativas de cada ejecutor. No se añaden dependencias de aplicación.

## 3. Ejecución
1. Definir matriz de escritorio con fallos independientes.
2. Conservar la preparación Linux y Android.
3. Revisar la configuración y observar las compilaciones de CI.

## 4. Rollback
Revertir el cambio de workflow sobre la base 4d584f76.

## 5. Criterios de aceptación
- [ ] Compilaciones de las cuatro plataformas aprobadas.
- [ ] Análisis y pruebas de CI aprobados.

## Corrección de CI
El primer job Windows falló antes de compilar porque flutter-action invocó unzip, ausente en el ejecutor. Se instalará y verificará la herramienta antes de preparar Flutter.

El contrato automatizado verificará los destinos de la matriz y el comando de compilación.

## Corrección del enlace en macOS
Añadir las opciones de frameworks al compilador C en Apple y verificar el resultado mediante la compilación release de CI.

## Recuperación del ejecutor
Usar macOS 15 Intel para el build de validación cuando el ejecutor ARM64 no inicia. Verificar el contrato de matriz y el resultado nativo en CI.

## Recuperación de dependencias Android
Habilitar el espejo de Maven Central únicamente en CI, conservar los repositorios existentes y verificar la configuración Gradle y el build Android de CI. Revertir el indicador y la configuración del espejo si falla la resolución.
