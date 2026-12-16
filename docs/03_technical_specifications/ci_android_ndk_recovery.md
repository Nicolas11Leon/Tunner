# Recuperación de instalación NDK en CI Android

- **ID:** DOC-CI-2026-NDK
- **Estado:** Review
- **Fecha de creación:** 2026-12-15
- **Última modificación:** 2026-12-15
- **Fase:** Global
- **Autor / Revisor:** Mantenedor de Tunner

## 1. Resumen ejecutivo

La compilación Android ha fallado al descargar un archivo NDK inválido. La preparación explícita del paquete permite detectar instalaciones incompletas y reintentar antes de compilar.

## 2. Contexto y fundamento

### 2.1 Problema
Los registros de los PR 980 y 984 muestran errores ZIP durante la instalación y ausencia posterior de source.properties. Repetir Gradle conserva el directorio incompleto.

### 2.2 Fundamento
La revisión del paquete debe coincidir con la versión solicitada por Gradle; la presencia de source.properties y del compilador permite verificar la instalación básica.

## 3. Especificación funcional

- REQ-01: Gradle y CI comparten la versión declarada en gradle.properties.
- REQ-02: CI valida el paquete antes de compilar y reintenta su instalación si está incompleto.
- REQ-03: Tras agotar los intentos, CI falla explícitamente.

### 3.2 Bordes
Una instalación válida se reutiliza. Una descarga incompleta se elimina únicamente del directorio de esa versión en el SDK del ejecutor.

## 4. Diseño técnico

### 4.1 Dominio
Sin cambios.

### 4.2 Infraestructura
Un script prepara el NDK mediante sdkmanager antes de la compilación.

### 4.3 Presentación
Sin cambios.

## 5. Rendimiento
La instalación se omite si el paquete está completo. No afecta la ejecución de la aplicación.

## 6. Validación
Comprobar sintaxis del script, rutas de instalación válida e incompleta y resultado del job Android.

## 7. Referencias
- Registros de CI de los PR 980 y 984.
- Configuración Android Gradle del proyecto.

## Ejecución macOS
Los jobs con macos-latest de los PR 982 y 983 permanecieron en cola durante más de 12 minutos; uno terminó cancelado sin pasos ejecutados. Se fija macos-15, una imagen arm64 soportada, para evitar migraciones implícitas de imagen. Esto no garantiza capacidad inmediata del proveedor.

Tras más de 15 minutos sin pasos ejecutados en macos-15, los controles comunes usan macos-15-intel, un pool independiente. La matriz de plataformas conserva la compilación Apple Silicon cuando corresponde. Los benchmarks comparan base y PR en el mismo host.

La imagen macOS 15 de GitHub incluye CMake. El benchmark verifica la herramienta preinstalada con cmake --version para evitar la actualización de Homebrew en cada PR.
