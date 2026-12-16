# UC-819 — Recuperar análisis de pista
## Actor y objetivo
El DJ carga una pista previamente analizada.
## Diagrama de casos de uso
```mermaid
flowchart LR
  DJ((DJ)) --> C([Cargar pista])
  C --> R([Recuperar análisis])
```
## Secuencia
```mermaid
sequenceDiagram
  actor DJ
  participant C as Controlador
  participant S as Caché
  DJ->>C: Cargar archivo
  C->>S: Consultar firma
  alt Registro válido
    S-->>C: Metadatos
  else Sin registro válido
    C->>C: Analizar archivo
    C->>S: Guardar análisis
  end
  C-->>DJ: Deck preparado
```
## Precondiciones
Archivo local accesible.
## Flujo principal
Recuperar metadatos y cues al cargar, y guardar las correcciones de cuadrícula.
## Flujos alternativos y errores
Ante firma distinta o registro inválido, analizar de nuevo. Un fallo de escritura permite continuar la sesión.
## Postcondiciones
La pista está cargada y el análisis válido queda disponible localmente cuando la escritura tiene éxito.
