# PLAN-ARCH-14 · Recuperación de ajustes de audio

Estado: En revisión · Fase: Global · Base: 4ce967ee · 2026-12-11

## Objetivo y alcance

Recuperar entradas válidas de ajustes persistidos cuando un campo del archivo tiene un tipo incompatible. Mantener las representaciones existentes y evitar convertir cadenas arbitrarias en valores numéricos.

## Dependencias

AppUserSettingsEntity ya valida cada colección y escalar antes de leerlos. AudioDeviceMatrixEntity requiere validación equivalente para sus campos y dispositivos anidados. La ruta de persistencia que trata JSON sintácticamente inválido conserva su política actual.

## Ejecución

1. Revisar los deserializadores y sus valores predeterminados.
2. Validar tipos de campos y dispositivos, conservando los restantes cuando una entrada es inválida.
3. Verificar JSON válido, campos inválidos independientes y dispositivos corruptos mediante pruebas dirigidas.
4. Confirmar análisis y formato de los archivos cambiados.

## Reversión y aceptación

Revertir el commit recupera el parser anterior. Debe mantenerse el roundtrip de datos válidos y restaurarse el resto de campos tras una entrada corrupta.
