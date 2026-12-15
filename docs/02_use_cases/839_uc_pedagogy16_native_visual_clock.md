# UC PEDAGOGY-16: Cursor de partitura sincronizado

```mermaid
flowchart LR
  U[Estudiante] --> P((Reproducir partitura))
  P --> C((Seguir cursor))
```
```mermaid
sequenceDiagram
  participant N as Secuenciador nativo
  participant C as Coordinador
  participant V as Pentagrama
  C->>N: Cargar partitura y reproducir
  V->>C: Consultar posición
  C->>N: Leer instantánea
  C-->>V: Posición en compás
```
Precondición: partitura activa. Poscondición: cursor alineado al transporte.
Flujo principal: proyectar ticks nativos al compás actual.
Alternativas: sin secuenciador disponible se usa el reloj local; pausa y parada conservan su semántica.
