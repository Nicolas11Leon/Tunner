# DOC-PEDAGOGY-2026-06: Restauración de mezcla Minus-One

- Estado: Review
- Creación y modificación: 2026-12-11
- Fase: Global
- Autor: Codex

## 1. Resumen ejecutivo
Conservar los ajustes de silencio y volumen de cada pista objetivo antes de activar Minus-One evita modificar la mezcla original al terminar o cambiar el instrumento.

## 2. Contexto y fundamento
La restauración previa fuerza volumen 0,85 y desactiva mute aunque el usuario haya elegido otro estado. La ganancia lineal y el estado mute son independientes de panorama y solo.

## 3. Especificación funcional
REQ-01: capturar volumen y mute de la pista al seleccionarla. REQ-02: restaurarlos al desactivar o cambiar objetivo. REQ-03: mantener intactas las demás pistas y sus modificaciones. Si la pista no existe, no se modifica la consola. El cambio manual del volumen o mute de la pista objetivo durante Minus-One se reemplaza con el estado previo al salir.

## 4. Diseño técnico
Dominio: entidades existentes de consola. Presentación: el controlador de sesión retiene únicamente el estado previo del objetivo. Infraestructura: sin cambios. No se introducen dependencias ni cambia el enrutamiento de audio.

## 5. Rendimiento
Memoria constante por sesión y operaciones de selección al interactuar; no se mide CPU o latencia en dispositivo.

## 6. QA
Probar activación y desactivación con volumen no predeterminado y mute previo, cambios de pista y conservación de las otras pistas. Ejecutar las regresiones existentes.

## 7. Referencias
Issue #771; contrato de `MixerConsoleEntity`.
