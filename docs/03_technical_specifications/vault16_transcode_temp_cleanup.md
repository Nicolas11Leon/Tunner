# Limpieza de temporales de transcodificación

## Metadatos del Documento

- **ID del Documento:** `DOC-VAULT-2026-016`
- **Título Oficial:** Limpieza acotada de directorios temporales de transcodificación
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 3
- **Autor / Revisor Principal:** Mantenedor de Tunner

## 1. Resumen Ejecutivo

La transcodificación crea un directorio `tunner_transcode_*` bajo el temporal del sistema y lo borra en `finally`. Si el proceso termina abruptamente, ese bloque no se ejecuta. Esta especificación agrega una limpieza al iniciar Tunner para recuperar exclusivamente directorios propios que hayan quedado huérfanos.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

`FfmpegAudioTranscoderService` ya retira su directorio temporal después de una ejecución normal o de un error Dart. Un cierre forzado del proceso puede dejar `input.*` y `output.wav`. El temporizador de la app no puede garantizar ejecución ante terminación abrupta, por lo que la recuperación ocurre en el próximo inicio.

### 2.2 Fundamento

No aplica fundamento musical. El límite máximo actual de cada proceso ffmpeg es 30 s; una retención de 24 h es 2,880 veces mayor, lo que evita clasificar una transcodificación activa como obsoleta por duración.

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** En el arranque, inspeccionar entradas directas del directorio temporal del sistema.
- **REQ-02:** Considerar solo directorios con nombre que empiece exactamente por `tunner_transcode_`.
- **REQ-03:** Borrar recursivamente solo aquellos con última modificación anterior a `now - 24 h`.
- **REQ-04:** Ignorar errores de stat/borrado por entrada, registrar el fallo con el logger y continuar con las restantes.
- **REQ-05:** No bloquear el renderizado inicial; la limpieza es asíncrona y no crítica.
- **REQ-06:** Mantener intacta la limpieza `finally` para operaciones activas y para el camino normal.

### 3.2 Casos de Borde y Condiciones de Error

- Raíz temporal inexistente o inaccesible: no se considera error fatal de arranque.
- Enlace simbólico o archivo con prefijo coincidente: no se sigue ni se elimina; solo directorios reales.
- Directorio reciente, aunque vacío: se conserva.
- Error al consultar una entrada o al borrarla: se continúa con las demás y se registra.

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

Sin cambios. La retención y las operaciones de archivos pertenecen a infraestructura.

### 4.2 Capa de Infraestructura / Datos

El servicio de transcodificación expone una operación de mantenimiento que acepta raíz y reloj inyectables para pruebas. En producción utiliza `Directory.systemTemp` y UTC local de `DateTime.now()`. Examina un solo nivel y aplica el prefijo de propietario antes de consultar o borrar.

### 4.3 Capa de Presentación

Sin cambios visuales. El punto de composición inicia el mantenimiento de forma asíncrona y no espera su finalización para llamar a `runApp`.

## 5. Criterios de Rendimiento y Benchmarking

- Solo una enumeración superficial por inicio; no se lee contenido de archivos.
- No afecta el callback de audio ni el hilo de renderizado.
- El umbral de 24 h deriva del timeout de 30 s de ffmpeg con margen de más de tres órdenes de magnitud.

## 6. Plan de Pruebas y Validación

- [x] Se borra directorio propio con edad superior a 24 h.
- [x] Se conserva directorio propio dentro del umbral y en el límite exacto.
- [x] Se conserva un directorio no relacionado incluso si es antiguo.
- [x] Se conserva un archivo con prefijo coincidente.
- [ ] La falla al borrar una entrada no detiene el procesamiento de otras.
- [ ] Verificar analyzer, regresiones dirigidas y CI.

## 7. Referencias Técnicas

1. [Plan VAULT-16](../01_implementation_plans/plan_vault16_transcode_temp_cleanup.md)
2. [UC-810](../02_use_cases/810_uc_vault16_limpieza_temporales_transcode.md)
3. [ADR-0321](../04_adrs/0321_vault16_transcode_temp_cleanup.md)
