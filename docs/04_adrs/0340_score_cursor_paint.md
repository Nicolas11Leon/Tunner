# ADR 0340: capa del cursor de partitura

- Estado: Aceptado
- Contexto: el cursor debe seguir el reloj con resolución de pantalla y PPQ.
- Decisión: interpolar el tick del transporte y repintar la capa dinámica con
  un ticker independiente del dibujo estático.
- Consecuencias: el ticker se detiene al pausar; el cursor comparte la geometría
  del compás con la partitura.
