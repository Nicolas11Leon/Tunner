# UC-273: operar con rutas lógicas del workspace

## Actor
Servicio de aplicación que lee o modifica archivos del workspace.

## Diagrama de casos de uso
```mermaid
flowchart LR
  App[Servicio de aplicación] --> Path((Resolver ruta del workspace))
  Path --> Disk((Repositorio local))
  Path --> Memory((Repositorio en memoria))
  Path --> Valid((Validar traversal y formato))
  Valid --> Result((Aplicar CRUD asíncrono))
```

## Diagrama de secuencia
```mermaid
sequenceDiagram
  actor App as Servicio
  participant Path as WorkspaceRelativePath
  participant Repo as Repositorio local o memoria
  App->>Repo: readFile('/Partituras/obra.xml')
  Repo->>Path: canonicalize()
  Path-->>Repo: /Partituras/obra.xml
  Repo->>Repo: resolver bajo raíz configurada
  Repo-->>App: Future<Uint8List>
  App->>Repo: saveFile('../escape', bytes)
  Repo->>Path: canonicalize()
  Path-->>Repo: ArgumentError
  Repo-->>App: Future falla; no se modifica almacenamiento
```

## Precondiciones
- El repositorio está configurado con una raíz de workspace independiente de las rutas operativas.
- El caller identifica rutas del árbol virtual, no rutas del host.

## Flujo principal
1. El caller entrega una ruta lógica del workspace, con o sin marcador `/` inicial.
2. El repositorio la canonicaliza al espacio de nombres virtual.
3. El adaptador local resuelve el segmento debajo de su raíz configurada; el adaptador en memoria usa la misma clave.
4. La operación asíncrona devuelve resultado o error de I/O.

## Flujos alternativos y de error
- **E1, traversal, NUL o prefijo de unidad:** se lanza `ArgumentError` antes de acceder al almacenamiento.
- **E2, ruta raíz en operación que requiere archivo/carpeta:** se rechaza; la apertura del explorador puede aceptar la raíz.
- **E3, archivo ausente en disco o memoria:** se devuelve el error de archivo ausente correspondiente.

## Postcondiciones
- Ambas implementaciones usan la misma clave lógica para rutas equivalentes.
- Una ruta inválida no produce lecturas ni escrituras fuera del workspace.
