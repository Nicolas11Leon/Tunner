# UC-843: Consultar progreso
## Actores
Estudiante.
```mermaid
flowchart LR
 A[Estudiante] --> B((Consultar logros))
 A --> C((Ajustar meta semanal))
```
## Secuencia
```mermaid
sequenceDiagram
 actor A as Estudiante
 participant V as Panel
 participant S as Registro local
 A->>V: Abrir progreso
 V->>S: Leer sesiones y meta
 S-->>V: Registro
 V-->>A: Racha y logros
 A->>V: Cambiar meta
 V->>S: Guardar meta
```
## Precondiciones y postcondiciones
Una sesión completada puede generar un informe. La meta elegida queda guardada localmente.
## Flujo principal
Registrar sesión, consultar racha y ajustar objetivo.
## Alternativas y errores
Sin sesiones se muestra progreso cero. Un error de almacenamiento se comunica al usuario.
