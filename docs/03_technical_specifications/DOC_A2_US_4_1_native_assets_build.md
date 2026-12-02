# Documentación Técnica: Build Nativo con Native Assets para las 5 Plataformas (A2-US-4.1)

- **ID del Documento:** `DOC-DSP-2026-A2-US-4-1`
- **Título Oficial:** `Build Nativo con Native Assets para las 5 Plataformas en Tunner`
- **Estado:** `Approved`
- **Fecha de Creación:** `2026-12-02`
- **Última Modificación:** `2026-12-02`
- **Fase Asociada:** `Fase 4`
- **Autor / Revisor Principal:** `Equipo de Arquitectura e Infraestructura DSP Tunner`

---

## 1. Resumen Ejecutivo

Esta especificación detalla la migración e integración del sistema de compilación de la biblioteca de procesamiento digital de señales en C99 (`libtunner_dsp`) hacia el estándar **Native Assets** de Dart/Flutter mediante el archivo `hook/build.dart`. Esto permite compilar la biblioteca nativa de manera automática y transparente para las cinco plataformas soportadas (Linux, Android, macOS, iOS y Windows) sin necesidad de copiar binarios estáticos a la raíz del repositorio, garantizando un aislamiento limpio y trazabilidad completa en la canalización de CI.

---

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Anteriormente, la biblioteca nativa dependía de scripts manuales de CMake (`scripts/build_native_dsp.sh`) que requerían la colocación manual o precompilada de artefactos compartidos en ubicaciones fijas o en la raíz del proyecto. Esto generaba acoplamiento de plataforma, posibles desincronizaciones en entornos de compilación cruzada y riesgo de contaminación del árbol de trabajo con binarios (`.so`, `.dll`, `.dylib`).

### 2.2 Fundamento Arquitectónico
El uso de `native_assets_cli` e invocación de `native_toolchain_c` en `hook/build.dart` permite que el compilador de Dart resuelva, compile y enlace los archivos fuente C desde `native/dsp/` durante el proceso de compilación del paquete, invocando los compiladores nativos del sistema host o de compilación cruzada correspondientes de manera determinista.

---

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos
- **REQ-01:** Existencia de `hook/build.dart` en la raíz del paquete utilizando la API oficial de `native_assets_cli`.
- **REQ-02:** Compilación de los fuentes en `native/dsp/` para las 5 plataformas (Linux, Android, macOS, iOS, Windows) utilizando CMake y `native_toolchain_c`.
- **REQ-03:** Cero persistencia o copiado de archivos binarios (`.so`, `.dll`, `.dylib`) en la raíz del repositorio o directorios de código fuente.

---

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Gancho de Compilación (`hook/build.dart`)
El archivo `hook/build.dart` analiza el entorno de compilación, invoca CMake para compilar la biblioteca estática o dinámica nativa optimizada con `-O3` y empaqueta el activo nativo para su consumo seguro mediante `dart:ffi`.

---

## 5. Plan de Pruebas y Validación (QA)
- Prueba unitaria de arquitectura en `test/core/architecture/a2_us_4_1_native_assets_build_test.dart`.
- Verificación en la canalización de CI de GitHub Actions (`.github/workflows/ci.yml`).
