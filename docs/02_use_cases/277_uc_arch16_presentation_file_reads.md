# UC-277: cargar audio y SoundFonts mediante gateways de dominio

**Actor:** Usuario que importa audio o selecciona un SoundFont. **Precondiciones:** la interfaz tiene un gateway de archivos inyectado. **Postcondiciones:** la presentación recibe bytes sin abrir rutas locales directamente y conserva el resultado del flujo existente.

## Diagrama de casos de uso

```mermaid
flowchart LR
    U[Usuario] --> A((Importar audio por ruta o drag-and-drop))
    U --> S((Seleccionar SoundFont))
    A --> G[Gateway de lectura de bytes]
    S --> G
    G --> I[Bytes para motor DJ o sintetizador]
    I --> R[Reproducción o timbres cargados]
```

## Precondiciones y postcondiciones

- **Precondiciones:** el usuario selecciona un archivo o entrega un payload con ruta/bytes; el módulo tiene inyectado el gateway.
- **Postcondiciones:** se entregan los bytes recibidos o el flujo conserva su fallback/error actual; presentación no interactúa con el filesystem.

## Flujo principal

1. La UI recibe el payload de audio o el archivo SoundFont del selector.
2. Si el payload ya contiene bytes, los usa directamente.
3. Si solo tiene una ruta, pregunta a `IStudioFileBytesReader` del gateway.
4. El adaptador lee la ruta y retorna bytes o ausencia de contenido.
5. DJ decodifica/transcodifica audio o el sintetizador carga el banco SF2.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    actor U as Usuario
    participant P as Presentación
    participant G as IStudioFileBytesReader
    participant D as Adaptador de infraestructura
    participant E as Motor DJ/SF2
    U->>P: Seleccionar archivo o soltar ruta
    alt El payload ya incluye bytes
        P->>E: Procesar bytes adjuntos
    else Solo se recibió una ruta
        P->>G: readFileBytes(path)
        G->>D: Leer bytes de la ruta
        D-->>G: bytes o null
        G-->>P: bytes o null
        opt Bytes disponibles
            P->>E: Procesar bytes
        end
    end
    E-->>P: Resultado, diagnóstico o fallback existente
    P-->>U: Estado de carga
```

## Flujos alternativos y errores

- **Gateway no implementa lectura:** no se usa `dart:io`; se conserva el fallback existente.
- **Lectura nula o vacía:** no se inicia decodificación; SoundFont informa carga fallida y DJ mantiene el estado/fallback actual.
- **Error de lectura:** el adaptador retorna el comportamiento de error acordado por su contrato; la presentación no abre archivos directamente.
- **Ruta relativa del workspace:** se consulta primero `StudioFileSystemRepository`, manteniendo confinamiento.
