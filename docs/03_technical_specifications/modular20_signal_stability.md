# MODULAR-20: estabilidad de cadenas del Rack

- ID: DOC-MODULAR-2026-832
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen
La partición existente mantiene la interfaz del Rack y el estado en archivos menores de 700 líneas. Se valida el transporte repetido entre módulos.

## 2. Fundamento
En una cadena lineal sin saturación la amplitud resultante es el producto de las ganancias. El bus limita las muestras normalizadas al intervalo [-1, 1].

## 3. Requisitos
REQ-01: verificar ganancias en tres conexiones. REQ-02: evitar ciclos de retorno. REQ-03: mantener muestras finitas y respetar el silencio.

## 4. Diseño
La prueba usa el SignalBus real y sus puertos; los nodos de prueba reenvían eventos PCM. Las decisiones de partición constan en ADR-0326 y ADR-0327.

## 5. Rendimiento
Se validan bloques repetidos sin introducir trabajo en el motor de audio.

## 6. Validación
Ejecutar la cadena, la regresión del Rack y el análisis estático.

## 7. Referencias
[SignalBus](../../lib/features/modular_rack/domain/signal_bus.dart).
