# UC 826: afinar B0

Actor: músico. Precondición: captura activa con frecuencia efectiva conocida.
Postcondición: se publica el tono grave cuando existe evidencia suficiente.

```mermaid
flowchart LR
  M[Músico] --> U((Afinar B0))
  U --> V((Validar evidencia))
```

```mermaid
sequenceDiagram
  participant C as Captura
  participant P as Pipeline
  C->>P: PCM
  P->>P: Estimar frecuencia y periodos disponibles
  P-->>C: Tono confirmado al completar ventana
```

Flujo principal: acumular muestras, estimar y confirmar. Alternativas: esperar
más muestras si faltan periodos; reiniciar al cambiar el muestreo.
