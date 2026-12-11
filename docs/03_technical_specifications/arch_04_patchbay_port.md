# Especificación ARCH-04: puerto de audio del patchbay

- **ID:** DOC-ARCH-2026-04
- **Estado:** Review; **Fecha:** 2026-12-11; **Fase:** P0
- **Autor:** Ingeniería Tunner

## 1. Resumen ejecutivo
El servicio de patchbay delega el enrutamiento, ganancia y silencio de audio a un contrato del dominio, sin conocer los servicios nativos.

## 2. Contexto y fundamento
El dominio importa actualmente implementaciones de infraestructura y de una funcionalidad, lo cual invierte la dirección de dependencia. Las interfaces abstractas de Dart permiten definir contratos independientes de su implementación ([Dart](https://dart.dev/language/class-modifiers)). La conversión lineal a dB sigue en el mezclador existente.

## 3. Requisitos y errores
- REQ-01: conexiones, ganancia y mute conservan sus comandos existentes.
- REQ-02: sin puerto, o sin motor nativo disponible, no se invocan comandos nativos; la matriz disponible se sigue actualizando.
- REQ-03: canales personalizados no reciben índices nativos.

## 4. Diseño
El dominio define un puerto de audio. Un adaptador en datos del sintetizador conserva las comprobaciones de disponibilidad y llama al motor y matriz. Presentación y procesamiento DSP no cambian.

## 5. Rendimiento
Las llamadas son síncronas como antes y no introducen temporizadores, hilos ni asignaciones periódicas. No se modifica el callback de audio.

## 6. Validación
Pruebas unitarias del puerto y el adaptador, análisis estático y pruebas del patchbay. La latencia acústica y el consumo no se alteran ni se miden en este cambio.

## 7. Referencias
[Dart: modificadores de clases](https://dart.dev/language/class-modifiers).
