# Validación de mezcla continua DJ

- ID: DOC-DJ-2026-823
- Estado: Review
- Creación y modificación: 2026-12-15
- Fase: 3
- Autor: Equipo Tunner

## 1. Resumen ejecutivo

Una prueba de integración reproduce una sesión de dos decks mediante el grafo nativo y controles de la consola.

## 2. Contexto y fundamento

El tiempo virtual se obtiene como frames / frecuencia de muestreo. Las señales sintéticas permiten detectar silencio, valores no finitos y fallos de transporte sin depender de dispositivos físicos.

## 3. Requisitos

- REQ-01: Ambos decks aportan señal durante la mezcla.
- REQ-02: Los cambios de tempo y los loops conservan una salida finita y audible.
- REQ-03: El crossfader permite aislar cada deck.
- Una sesión virtual no mide latencia del dispositivo ni deriva de un reloj físico.

## 4. Diseño

La prueba utiliza el modelo de vista, el servicio de decks y la interfaz FFI del motor. El grafo renderiza bloques con señales conocidas y el test evalúa su energía y estado.

## 5. Rendimiento

Se reutilizan buffers de salida y se limita el tamaño de las señales de entrada. El tiempo de sesión se calcula a partir de frames renderizados.

## 6. Validación

- [ ] Verificar cambios de tempo y loop en ambos decks.
- [ ] Comprobar energía y valores finitos a lo largo de la sesión.
- [ ] Comprobar aislamiento de cada extremo del crossfader.

## 7. Referencias

- Contrato ABI del motor nativo y especificación DJ-05.
