# DOC-DJ-2026-872 — Saltos de pulso en ambos decks

- Estado: Approved
- Creación y modificación: 2026-12-15
- Fase: Global
- Autor: Mantenedor Tunner

## 1. Resumen ejecutivo
Los decks permiten saltar uno, cuatro, ocho o dieciséis pulsos en ambos sentidos mediante controles independientes.

## 2. Contexto y fundamento
Los controles actuales ofrecen cuatro pulsos. La posición se mide en tiempo de la pista: un pulso dura 60000 / BPM original milisegundos. El multiplicador de reproducción cambia el tiempo real transcurrido y no la distancia en la pista. Con cuantización activa se ajusta el destino a la rejilla.

## 3. Especificación
- REQ-01: Cada deck permite elegir 1, 4, 8 o 16 pulsos y saltar en ambos sentidos.
- REQ-02: El salto respeta los límites de la pista y la rejilla cuando está activa.
- REQ-03: El reproductor recibe la posición resultante; Slip conserva su posición independiente.
- Los valores no finitos se ignoran.

## 4. Diseño
### 4.1 Dominio
El motor calcula la distancia en tiempo de pista y el orquestador aplica la rejilla.
### 4.2 Datos
El controlador solicita al reproductor existente el desplazamiento.
### 4.3 Presentación
Cada deck mantiene su selección de distancia en un control reutilizable.

## 5. Rendimiento
El cálculo es constante y no incorpora trabajo al bucle de audio.

## 6. Validación
Comprobar ambos decks, sentidos, distancias, límites, cambios de velocidad y cuantización.

## 7. Referencias
Incidencia #675; motor DjBeatGrid existente.
