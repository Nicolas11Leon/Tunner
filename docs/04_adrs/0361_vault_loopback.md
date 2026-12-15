# ADR 0361 — Calibración física de retorno

## Estado
Aceptado

## Contexto
El retardo de una toma depende de la ruta de entrada y salida, los búferes y la planificación del sistema. El tamaño nominal del búfer no mide el retorno.

## Decisión
Medir una señal de referencia por el mismo canal usado para el acompañamiento, correlacionarla con la entrada y guardar el retardo asociado a la configuración. Precargar el audio antes de marcar el inicio de reproducción. Recortar la captura y colocarla en la posición original.

## Consecuencias
La calibración requiere conexión física y dispositivos identificables. Un cambio de ruta exige otro perfil. El resultado incluye el trayecto de salida y entrada y puede variar con la carga del sistema.
