# Verificación automatizada de secretos

- **ID del Documento:** DOC-QA-2026-19
- **Estado:** Review
- **Fecha de Creación / Última Modificación:** 2026-12-11
- **Fase Asociada:** Global
- **Autor / Revisor Principal:** Equipo Tunner

## 1. Resumen Ejecutivo

El análisis automático de la instantánea del repositorio busca patrones de credenciales en cada PR y push a ramas principales, incluidos cambios solo de documentación.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema
Un secreto añadido accidentalmente puede pasar inadvertido en una revisión manual.

### 2.2 Fundamento
Gitleaks combina reglas de patrones y entropía. Un resultado limpio no demuestra ausencia de todos los secretos ni cubre el historial anterior.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento y requerimientos
- **REQ-01:** Escanear los archivos del checkout en PR y pushes a main, qa y develop; fallar ante hallazgos o errores.
- **REQ-02:** Fijar la versión del escáner y verificar el SHA-256 del binario descargado.
- **REQ-03:** Redactar los valores detectados en el registro y no publicar artefactos de hallazgos.

### 3.2 Casos de borde y errores
Una excepción exacta cubre la clave pública de proyecto de Sonar, previamente detectada como falso positivo; no se excluye ningún archivo. Un secreto detectado requiere revocación y tratamiento, no una exclusión automática.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio
No se modifica.

### 4.2 Capa de Infraestructura / Datos
Workflow independiente, sin permisos de escritura; Gitleaks analiza el árbol actual, no el historial ni los archivos ignorados por el checkout.

### 4.3 Capa de Presentación
No se modifica.

## 5. Criterios de Rendimiento y Benchmarking

El escaneo es un trabajo independiente de CI y no afecta la ejecución de audio ni la aplicación.

## 6. Plan de Pruebas y Validación (QA)

- Verificar que el árbol base pasa con la excepción específica.
- Insertar un token sintético temporal y comprobar que el detector devuelve fallo sin mostrar su valor.
- Comprobar que un archivo no relacionado no activa la excepción.
- La ejecución real en GitHub Actions se valida en el PR.

## 7. Referencias Técnicas y Bibliografía

- [Gitleaks](https://github.com/gitleaks/gitleaks/tree/v8.30.1)
- [GitHub Actions: workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax)
