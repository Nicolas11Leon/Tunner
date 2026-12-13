# ADR-0300: Gating de despacho broadcast según listeners

- **Status:** Accepted
- **Context:** La auditoría del issue #562 encuentra 23 controladores broadcast actuales, no 46. Algunos productores de alta frecuencia construyen o escalan valores que los broadcasts descartan cuando no tienen suscriptores. El drenaje maestro de 20 ms, en cambio, sostiene escritura de audio y no depende de la UI.
- **Decision:** Consultar `hasListener` antes de construir/publicar eventos de alta frecuencia y antes de escalar payloads de destinos SignalBus. Mantener los timers de audio, captura y transporte activos según su estado funcional.
- **Consequences:** Menor trabajo y asignación en rutas no observadas. La semántica de eventos para suscriptores activos permanece igual. Las pruebas deben asegurar despacho a destinos escuchados aunque el stream source no tenga listener y proteger captura/reloj activos.
