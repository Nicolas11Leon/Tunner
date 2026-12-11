# PLAN-AUD-03 · Exportación de stems desde MCP

Global · Revisión · 2026-12-10 · Codex · Base 4ce967ee

## Objetivo

Restablecer el render multicanal en el isolate de exportación. La prueba de integración falla al transferir un Future propiedad del servicio de captura.

## Dependencias y pasos

Conservar la configuración de síntesis, el banco SF2 y la validación de rutas de SynthDroneMcpHandlers2. Tomar una copia del nombre de la raíz antes de crear el proveedor de ruta. El proveedor y el render comparten entorno léxico en Dart VM. Evitar que cualquiera capture el manejador MCP. Verificar exportación completa y preservación del estado con las pruebas existentes de render offline y MCP.

## Reversión y aceptación

Revertir este commit recupera el comportamiento anterior. Para aceptar, ambos caminos de exportación (partitura completa y jerárquica) deben escribir archivos válidos sin errores de serialización y respetar el directorio de la sesión.
