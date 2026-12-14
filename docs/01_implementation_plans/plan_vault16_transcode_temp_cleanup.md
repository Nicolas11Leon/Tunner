# Plan de Implementación: VAULT-16, limpieza de temporales de transcodificación

## Metadatos del Plan

- **ID del Plan:** `PLAN-F3-VAULT-2026-016`
- **Título de la Implementación:** Limpieza de directorios huérfanos de transcodificación
- **Fase del Proyecto:** Fase 3
- **Estado:** En Progreso
- **ADR Relacionado:** [ADR-0321](../../04_adrs/0321_vault16_transcode_temp_cleanup.md)
- **Documento Funcional Base:** [Especificación VAULT-16](../../03_technical_specifications/vault16_transcode_temp_cleanup.md)

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Evitar que un cierre forzado deje acumulados directorios `tunner_transcode_*` en el temporal del sistema. Las llamadas normales ya eliminan su directorio en `finally`; el arranque de la aplicación retirará únicamente directorios de Tunner con más de 24 horas.

### 1.2 Límites del Alcance

- **Incluido:** barrido acotado al directorio temporal raíz, filtro exacto de prefijo, umbral documentado, manejo independiente de errores y pruebas con directorio temporal inyectado.
- **Excluido:** limpiar temporales de otros servicios, recorrer subdirectorios arbitrarios, borrar archivos por extensión o cambiar el proceso de transcodificación.

## 2. Análisis de Dependencias y Tecnologías

- **Versiones de SDK:** se conservan las versiones fijadas por el proyecto; no se añaden dependencias.
- **Riesgo tecnológico:** sin FFI ni cambio de plugins. Es una operación de infraestructura Dart asíncrona ejecutada una vez al iniciar.
- **Seguridad de concurrencia:** el umbral de 24 horas excede ampliamente el límite de 30 segundos de cada transcodificación; una tarea válida no se clasifica como obsoleta.

## 3. Plan Paso a Paso de Ejecución

### Paso 1: Contrato y diseño
- [x] Especificar prefijo, raíz, edad mínima y manejo de errores.
- [x] Añadir el caso de uso y el ADR.

### Paso 2: Infraestructura
- [x] Implementar barrido asíncrono limitado a directorios propios de Tunner.
- [x] Invocarlo durante el arranque sin bloquear la primera pantalla.

### Paso 3: Presentación
- [x] Sin cambios de UI; el trabajo queda en infraestructura y arranque.

### Paso 4: Pruebas, verificación y limpieza
- [x] Probar borrado de directorios antiguos, recientes, archivos y temporales ajenos.
- [x] Ejecutar pruebas dirigidas (11 aprobadas) y `flutter analyze --no-pub` sin incidencias.
- [x] Revisar tamaño del cambio y `git diff --check`.
- [ ] CI completa y secret scan del PR verdes.

## 4. Estrategia de Rollback

- **Punto de Restauración Git:** `650676e2` (base `qa`).
- **Mitigación:** revertir la llamada de arranque y el barrido; el `finally` existente conserva la limpieza de cada transcodificación normal.

## 5. Criterios de Aceptación

- [ ] Solo se eliminan directorios cuyo nombre empieza exactamente por `tunner_transcode_` y cuya edad supera 24 horas.
- [ ] Una entrada con permisos/estado inesperado no impide limpiar las demás ni iniciar la app.
- [ ] Las pruebas cubren directorios antiguos, recientes y nombres ajenos.
- [ ] `flutter analyze --no-pub`, suites dirigidas, CI y secret scan quedan verdes.
- [ ] ADR, especificación y UC permanecen enlazados y coherentes.
