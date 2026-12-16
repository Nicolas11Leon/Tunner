# ADR-0317: Sidechain ducking entre pistas en el grafo C11

- **Estado:** Aceptado
- **Fecha:** 2026-12-14
- **Contexto:** El grafo C11 mezcla pistas independientes, pero no existe una ruta de control para reducir una pista de música ante la actividad de una pista de voz. La mezcla actual procesa y suma cada pista en orden, por lo que una clave de índice posterior no está disponible al mezclar el objetivo. El callback no puede bloquear ni asignar memoria.
- **Decisión:** Preparar cada bloque de pista, tras su cadena DSP, en buffers estéreo fijos reservados con el motor; luego ejecutar la mezcla y consultar por frame la clave configurada. Mantener comandos POD actuales añadiendo tipos nuevos que reutilizan sus campos, sin cambiar tamaño/alineación ABI. Aplicar envelope follower peak estéreo y compresión hard-knee por muestra en la pista objetivo, antes de rutas/envíos. Deshabilitar por defecto y validar todos los parámetros antes de reemplazar estado activo.
- **Consecuencias positivas:** La clave puede tener cualquier índice; control sample-accurate; no hay asignación, lock o I/O en callback; no se requiere dependencia ni servicio externo.
- **Consecuencias negativas:** El grafo reserva 512 KiB adicionales con límites actuales; el render tiene un recorrido adicional de buffers; el efecto nativo no incluye UI hasta una historia posterior.
- **Alternativas consideradas:** detectar solo pico de bloque (respuesta y dependencia del tamaño de bloque inadecuadas); restringir clave a índices anteriores (resultado dependiente del orden); añadir buffers dinámicos (no determinista); procesar ducking en Dart (fuera del callback y con latencia variable).
- **Compatibilidad:** Comandos nuevos, sidechain deshabilitado al crear el motor. Se conservan la estructura y alineación del comando existente y el comportamiento previo de mezcla cuando el efecto está apagado.
