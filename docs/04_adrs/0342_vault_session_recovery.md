# ADR 0342: persistencia de sesión de la bóveda

- Estado: Aceptado

## Contexto
La línea de tiempo vive en memoria y una terminación inesperada puede perder ediciones.

## Decisión
Guardar instantáneas versionadas mediante el repositorio de archivos. Serializar escrituras y conservar solo el último estado pendiente. La implementación local reemplaza archivos atómicamente. Vincular el estado privado del ViewModel mediante una unidad Dart.

## Consecuencias
La última escritura completa queda disponible tras reiniciar. Si la escritura falla se reintenta mientras la sesión está abierta. ARCH-2 registra la unidad vinculada.
