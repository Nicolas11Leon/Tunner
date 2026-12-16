# Plan de implementación — QA-11 Release semántico

## Metadatos del Plan

- **ID del Plan:** `PLAN-QA-11-2026-01`
- **Título de la Implementación:** Automatizar releases semánticos al promover `qa` a `main`
- **Fase del Proyecto:** Fase 4
- **Estado:** En Progreso
- **ADR Relacionado:** N/A; se reutiliza GitHub Actions existente
- **Documento Funcional Base:** [Especificación técnica QA-11](../03_technical_specifications/qa11_release_semantico.md)

## 1. Alcance y Objetivos

### 1.1 Objetivo Primario

Al fusionar a `main` un pull request cuya rama origen sea `qa`, calcular la siguiente versión SemVer, generar notas desde el tag estable anterior, crear el release y ejecutar el workflow multiplataforma existente sobre el commit promovido.

### 1.2 Límites del Alcance

- **Incluido:** workflow de promoción, regla de etiquetas SemVer con incremento `patch` por defecto, llamada reutilizable al build existente, publicación condicionada al éxito de los builds requeridos, documentación y verificación automatizada.
- **Excluido:** publicar releases para cualquier otra rama, generar cambios de código fuente en `pubspec.yaml`, firmar artefactos y cambiar la política de aprobación de promociones.

## 2. Análisis de Dependencias y Tecnologías

- **SDKs:** No aplica; la automatización usa GitHub Actions, GitHub CLI preinstalado y Bash.
- **Riesgo tecnológico:** No añade dependencias de aplicación ni afecta el runtime Flutter.
- **Permisos:** `contents: write` para tag/release y `pull-requests: read` para leer metadatos de promoción.

## 3. Plan Paso a Paso

1. [x] Documentar el comportamiento y sus límites.
2. [x] Crear workflow que valide una promoción fusionada `qa` → `main`.
3. [x] Calcular siguiente versión usando etiquetas `semver:major`, `semver:minor` o `semver:patch`; usar `patch` por defecto.
4. [x] Crear release con notas generadas desde el tag estable anterior y reutilizar el workflow de builds multiplataforma.
5. [x] Hacer que la publicación falle de forma segura si falla un build requerido.
6. [x] Validar sintaxis YAML, reglas de versión y verificaciones locales disponibles.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** commit base `935e2424`.
- **Mitigación Inmediata:** revertir el PR de workflow; las promociones y los tags ya existentes no se modifican.

## 5. Criterios de Aceptación

- La automatización se ejecuta únicamente tras una promoción fusionada de `qa` a `main`.
- Las etiquetas SemVer son mutuamente excluyentes y el valor por defecto es `patch`.
- Release y artefactos apuntan al mismo commit promovido; los reintentos no crean otro tag para ese commit.
- No se publica un release si falla un build requerido.
- La documentación y pruebas de workflow pasan junto con el análisis del repositorio.
