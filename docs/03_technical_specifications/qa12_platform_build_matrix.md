# Matriz de compilación de aplicaciones por plataforma

- **ID:** DOC-QA-2026-012
- **Estado:** Review
- **Fecha de creación:** 2026-12-15
- **Última modificación:** 2026-12-15
- **Fase:** Global
- **Autor / Revisor:** Mantenedor de Tunner

## 1. Resumen ejecutivo
CI debe detectar fallos de compilación de plugins y FFI en cada plataforma soportada.

## 2. Contexto y fundamento
### 2.1 Problema
Las compilaciones de aplicación cubren Linux y Android; los chequeos nativos de Windows y macOS no compilan la aplicación Flutter.
### 2.2 Fundamento
Cada plataforma requiere su toolchain y sus plugins correspondientes.

## 3. Especificación
- REQ-01: Compilar aplicaciones release en Linux, macOS, Windows y Android.
- REQ-02: Informar cada resultado por plataforma sin cancelar las demás por un fallo.
- Bordes: las compilaciones macOS de CI no requieren identidad de distribución.

## 4. Diseño
### 4.1 Dominio
Sin cambios.
### 4.2 Infraestructura
Una matriz de escritorio usa ejecutores nativos. Android conserva su preparación de SDK independiente.
### 4.3 Presentación
Sin cambios.

## 5. Rendimiento
Los jobs se ejecutan en paralelo con límites de tiempo por plataforma.

## 6. Validación
Verificar la configuración y los cuatro resultados de CI. Las compilaciones de escritorio no sustituyen pruebas en dispositivos.

## 7. Referencias
- Workflow .github/workflows/ci.yml
- Issue #822

## Enlace de audio en Apple
La compilación de la aplicación enlaza el motor C con CoreFoundation, CoreAudio y AudioToolbox. El constructor del SDK solo aplica su lista de frameworks a Objective-C; el hook pasa las opciones de enlace explícitas para fuentes C.

## Disponibilidad del ejecutor macOS
La ejecución ARM64 se canceló sin iniciar pasos en dos intentos de CI. La matriz de validación usa macOS 15 Intel, disponible en los trabajos de DSP del mismo proyecto. La publicación ARM64 conserva su flujo específico.

## Descarga de dependencias Android en CI
Maven Central respondió HTTP 429 al resolver Kotlin y ASM del plugin desktop_drop en dos ejecuciones. CI habilita el espejo de Maven Central alojado en Google Cloud para repositorios de compilación y dependencias. Se mantienen google() y mavenCentral() como alternativas. Referencia: https://docs.cloud.google.com/docs/buildpacks/java#google_cloud_hosted_maven_central_mirror
