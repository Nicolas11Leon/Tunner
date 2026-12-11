# DOC-AUD-03 · Transferencia de estado en el exportador de stems

Global · Revisión · 2026-12-10 · Codex

## Fundamento

Dos closures del mismo método pueden compartir el contexto capturado por la VM. La closure del proveedor de ruta accedía a ctx mediante this. Por esa vía Isolate.run intentaba transferir también la fachada, la raíz de composición y el Future de captura. El stack de la auditoría identifica esa cadena.

## Contrato y diseño

El hilo de la sesión valida el subdirectorio y obtiene una ruta canónica inmutable. El isolate usa los datos musicales, la configuración del sintetizador y el banco seleccionados. La persistencia continúa en el hilo de la sesión después del render y del control de cancelación. No cambian el formato de exportación ni las firmas públicas.

## Rendimiento y verificación

Una referencia String basta para la ruta. El render sigue fuera del isolate principal. Las pruebas existentes de mcp_synth_dsp_modules y a2_us_4_6_unified_offline_render comprueban los archivos generados y el estado del servicio de síntesis.
