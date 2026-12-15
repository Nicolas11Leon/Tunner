# UC NOTATION-01: Intercambio MusicXML comprimido

## Actores y caso de uso
```mermaid
flowchart LR
  U[Editor] --> I((Importar MXL))
  U --> E((Exportar MXL))
```

## Secuencia
```mermaid
sequenceDiagram
  actor U as Editor
  participant C as Contenedor
  participant P as Partitura
  U->>C: Importar archivo
  C->>C: Validar rutas y manifiesto
  C->>P: Leer MusicXML principal
  P-->>U: Partes y notación
  U->>C: Exportar partitura
  C-->>U: Archivo MXL
```

**Precondiciones:** archivo local legible o partitura activa.
**Postcondiciones:** partes disponibles o contenedor válido para otro editor.
**Flujo principal:** resolver la raíz, interpretar partes y empaquetar la salida con manifiesto.
**Alternativas y errores:** admitir archivos antiguos sin manifiesto mediante búsqueda segura; rechazar rutas peligrosas, raíces inválidas y archivos excesivos.
