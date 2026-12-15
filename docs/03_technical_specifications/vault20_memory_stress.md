# VAULT-20: prueba de presupuesto de PCM

- ID: DOC-VAULT-2026-828
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen
La prueba carga más de 50 clips y comprueba el tamaño de los buffers y su
selección para mezcla.

## 2. Fundamento
Un Float32 ocupa cuatro bytes. Para C activos de N muestras mono, el
presupuesto de datos es 4 C N bytes, sin contar metadatos y sobrecarga del VM.

## 3. Requisitos
- REQ-01: seleccionar solo PCM de activos audibles referenciados.
- REQ-02: eliminar referencias del repositorio tras borrar activos.
- REQ-03: conservar activos de archivo sin PCM completo.

## 4. Diseño
La prueba usa el repositorio y el selector reales. El repositorio conserva
metadatos de archivos sin cargar PCM; el selector devuelve las referencias de
los activos que necesita la mezcla.

## 5. Rendimiento
Se mide el tamaño de los buffers, no el RSS total del proceso ni el momento
de ejecución del recolector de basura.

## 6. Validación
Ejecutar ciclos de carga y borrado con 64 clips y comparar bytes e identidad
de buffers. Verificar mezcla con pistas silenciadas.

## 7. Referencias
[Selector de mezcla](../../lib/features/media_vault/data/timeline_mixdown_isolate_helper.dart).
