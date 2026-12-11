# Plan de implementación: escaneo de secretos

- **ID del Plan:** PLAN-GLOBAL-QA19-2026-01
- **Fase del Proyecto:** Global
- **Estado:** En Progreso
- **ADR Relacionado:** N/A (control aislado de CI; sin cambio de arquitectura de aplicación)
- **Documento Funcional Base:** [Especificación QA-19](../03_technical_specifications/DOC_QA_19_escaneo_secretos.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario
Detectar patrones conocidos de secretos en la instantánea de cada PR y push a ramas principales.

### 1.2 Límites del Alcance
- **Incluido:** workflow independiente, versión y digest fijados, regla precisa de falso positivo, validación con token sintético.
- **Excluido:** garantía absoluta, escaneo retrospectivo de historia, rotación de secretos y cambios al producto.

## 2. Análisis de Dependencias y Tecnologías

Gitleaks 8.30.1 para Linux, descargado de la publicación oficial con verificación SHA-256; sin dependencias de Flutter ni FFI. La disponibilidad de GitHub Releases afecta la ejecución.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Capa de Dominio
No aplica.

### Paso 2: Capa de Infraestructura / Datos
Configurar escáner, excepción específica y workflow de solo lectura.

### Paso 3: Capa de Presentación
No aplica.

### Paso 4: Pruebas, Verificación y Limpieza
Ejecutar el escaneo base y pruebas con muestras sintéticas; comprobar sintaxis y diff. Flutter analyze y tests completos no se alteran y se ejecutarán según la disponibilidad del entorno y CI.

## 4. Estrategia de Rollback

Punto de restauración: commit base de qa. Revertir el commit del workflow y configuración si bloquea incorrectamente el desarrollo.

## 5. Criterios de Aceptación

- [ ] El escáner encuentra una credencial sintética y falla sin divulgarla.
- [ ] La instantánea base no produce falsos positivos conocidos.
- [ ] El PR independiente apunta a qa; revisión y aprobación del mantenedor antes del merge.
