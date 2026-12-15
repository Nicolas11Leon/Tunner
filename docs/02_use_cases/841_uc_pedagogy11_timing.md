# UC-841: Recibir feedback rítmico
## Actores
Estudiante.

```mermaid
flowchart LR
 A[Estudiante] --> P((Practicar))
 A --> F((Consultar desviación))
```

## Secuencia
```mermaid
sequenceDiagram
 actor A as Estudiante
 participant D as Detector
 participant R as Evaluador
 participant V as Pentagrama
 A->>D: Tocar nota
 D->>R: Ataque y posición
 R->>V: Desviación estimada
 V-->>A: Indicación breve
```

## Precondiciones
Práctica activa con partitura y captura disponible.

## Postcondiciones
La indicación se oculta al cambiar de compás o detenerse.

## Flujo principal
Se detecta un ataque, se compara con el ataque previsto y se muestra su desviación si supera la tolerancia.

## Alternativas y errores
El silencio y las notas sostenidas no generan avisos. Si no hay ataque previsto no se muestra desviación.
