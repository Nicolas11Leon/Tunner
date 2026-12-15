# UC-844: Practicar con teclado
## Actores
Estudiante.
```mermaid
flowchart LR
 A[Estudiante] --> B((Elegir lección))
 A --> C((Tocar tecla))
 A --> D((Consultar progreso))
```
## Secuencia
```mermaid
sequenceDiagram
 actor A as Estudiante
 participant V as Teclado
 participant M as ViewModel
 participant E as Evaluador
 A->>V: Mantener tecla
 V->>M: Altura MIDI
 M->>E: Tramas de altura
 E-->>M: Progreso
 M-->>V: Actualizar
 A->>V: Soltar
 V->>M: Detener entrada
```
## Precondiciones
Existe una lección guiada disponible.
## Postcondiciones
La nota se libera y el progreso permanece disponible.
## Flujo principal
Elegir lección, tocar notas y consultar el avance.
## Alternativas y errores
Una tecla incorrecta no completa el paso. Al cerrar se detiene el temporizador.
