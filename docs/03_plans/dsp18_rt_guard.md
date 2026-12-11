# PLAN-DSP-18 · Verificación de la ruta de render

Global · En revisión · 2026-12-10 · Codex · SHA base 4ce967ee

## Alcance y dependencias

El test existente inspecciona desde el punto de entrada hasta el fin del archivo. Cuenta asignaciones legítimas del decodificador offline y omite funciones llamadas antes de ese punto. Sustituirlo por una comprobación del camino ejecutado en Linux y conservar en Flutter la comprobación del enlace del callback al render que se instrumenta.

## Pasos

Compilar los fuentes reales C11 con wrappers de enlace GNU. Construir el motor fuera de la ventana medida, comprobar la alineación de los medidores FFI, accionar la cola y renderizar con entrada y salida intercaladas y planares. Ejecutar la sonda en CI incluso si la caché DSP acierta.

## Reversión y aceptación

Revertir el commit restaura el gate anterior. La prueba debe detectar operaciones de heap y mutex, validar que los contadores avanzan y salir con error si la ruta instrumentada viola el contrato.
