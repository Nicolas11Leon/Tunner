# UC-291: Importar y preescuchar audio file-backed en Media Vault

- **ID del Caso de Uso:** UC-291-VAULT03-FILE-BACKED
- **Nombre Canónico:** Importar y preescuchar audio local de Media Vault
- **Fase Asociada:** Fase 2
- **Actor Principal:** Músico
- **Actores Secundarios:** Gateway de archivos, filesystem de workspace, motor de audio nativo
- **Estado:** Review

## 1. Descripción breve y propósito

Permite catalogar audio largo sin mantener una copia completa de bytes y PCM en memoria y reproducir una preescucha local mediante streaming.

## 2. Diagrama de caso de uso

```mermaid
flowchart LR
    M((Músico))
    subgraph Tunner["Tunner local"]
      UC([UC-291 Importar y preescuchar audio])
      GW[Gateway de archivos]
      FS[Workspace confinado]
      CAT[Catálogo Media Vault]
      ENG[Decoder streaming DSP-13A]
    end
    M --> UC
    UC --> GW
    UC --> FS
    UC --> CAT
    UC --> ENG
```

## 3. Precondiciones y postcondiciones

### 3.1 Precondiciones
1. El usuario seleccionó un archivo de audio local.
2. Existe acceso al repositorio del workspace y al motor de audio para preescucha.

### 3.2 Postcondiciones
1. El catálogo conserva metadata, waveform acotada y ruta relativa confinada.
2. El preview usa la fuente por archivo y no un WAV completo en memoria.
3. Una importación sin ruta continúa por el fallback por bytes.

## 4. Diagrama de flujo y secuencia

```mermaid
sequenceDiagram
  autonumber
  actor U as Usuario
  participant VM as MediaVaultViewModel
  participant GW as Gateway local
  participant FS as Repositorio workspace
  participant IO as Analizador incremental
  participant CAT as Catálogo
  participant ENG as Canal DSP-13A
  U->>VM: Seleccionar archivo
  VM->>GW: pickFileForStreaming()
  GW-->>VM: nombre, path y stream
  VM->>FS: Copiar stream a ruta lógica segura
  FS-->>VM: ruta lógica y duración
  VM->>IO: Analizar ventanas acotadas
  IO-->>VM: metadatos y picos limitados
  VM->>CAT: Persistir catálogo v2
  U->>VM: Preescuchar activo
  VM->>FS: Resolver ruta lógica confinada
  FS-->>VM: ruta local validada
  VM->>ENG: loadFileStreamSource(path), play()
  ENG-->>U: Audio reproducido por streaming
```

## 5. Flujo principal

1. El ViewModel solicita un archivo al gateway.
2. Si hay path y capacidades de streaming, copia el stream al workspace confinado usando escritura temporal y commit atómico.
3. Analiza duración y picos en una pasada acotada; descarta buffers por ventana.
4. Persiste metadata, versión de catálogo y ruta relativa, sin PCM/raw bytes.
5. Para preview, resuelve y valida la ruta y carga el canal nativo por path.

## 6. Flujos alternativos y excepciones

- **A1 Sin ruta:** importar mediante el port existente `importBytes`.
- **E1 Archivo ausente:** conservar metadata, informar el problema y no iniciar playback.
- **E2 Ruta inválida o fuera de raíz:** rechazar resolución, no abrir archivo.
- **E3 Fallo durante copia:** borrar temporal y no registrar el activo.
- **E4 Catálogo legacy:** leer campos previos como `rawBytesBase64` y usar el fallback existente.

## 7. Criterios de calidad

- La memoria de importación no escala con duración total.
- Ningún acceso de presentación a disco directo.
- El decoder no usa polling ocupado y conserva lifecycle stop/dispose.
