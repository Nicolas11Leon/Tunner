# Caso de Uso 296: Preescuchar una pista en salida Cue antes de cargarla

## Metadatos del caso de uso

- **ID:** `UC-296-DJ20-CUE-PREVIEW`
- **Actor principal:** DJ / músico
- **Actores secundarios:** Loader DJ, ViewModel, servicio Cue, motor C11/miniaudio, dispositivo Cue
- **Estado:** Draft

## 1. Propósito

Audicionar brevemente un preset o una obra curada desde el navegador DJ, sin cargarla en un deck y sin enrutarla al master.

## 2. Diagrama de caso de uso

```mermaid
flowchart LR
  DJ((DJ / músico))
  subgraph Tunner["Tunner local"]
    Browse["Navegar presets u obras"]
    Preview["Solicitar preescucha"]
    Select["Validar Cue físico seleccionado"]
    Play["Reproducir hasta 10 s por Cue"]
    Stop["Detener y liberar preview"]
    Load["Cargar en Deck A/B"]
  end
  Cue[("Salida Cue física")]
  DJ --> Browse --> Preview --> Select --> Play --> Cue
  DJ --> Load
  Preview --> Stop
```

## 3. Precondiciones y postcondiciones

### Precondiciones

1. El loader muestra una fila Club o Repertorio con audio generable.
2. Está configurado y enumerado un dispositivo físico como salida Cue.

### Postcondiciones

1. Se escucha como máximo una muestra; termina en el fin de audio, al salir del hover o al cerrar el loader.
2. Decks, master, carga seleccionada y transporte conservan su estado previo.
3. Si Cue no puede validarse, el preview no suena por otro dispositivo.

## 4. Diagrama de secuencia

```mermaid
sequenceDiagram
  autonumber
  actor DJ
  participant UI as Navegador DJ
  participant VM as DjConsoleViewModel
  participant Cue as DjCuePreviewPlayer
  participant FFI as Motor C11 aislado
  participant Out as Salida Cue física
  DJ->>UI: hover, clic derecho o «Preescucha Cue»
  UI->>VM: muestras PCM y sample rate
  VM->>Cue: preview(muestras)
  Cue->>FFI: enumerar y validar ID Cue
  alt ID físico coincide
    Cue->>FFI: configurar salida; cargar clip PCM
    Cue->>FFI: iniciar playback-only
    FFI-->>Out: muestra estéreo duplicada desde mono
    Cue-->>UI: preview iniciado
    opt salir del elemento, terminar muestra o cerrar loader
      UI->>VM: detener preview
      VM->>Cue: stop()
      Cue->>FFI: detener dispositivo y liberar
    end
  else ID ausente/desconectado
    Cue-->>UI: no disponible; master y decks intactos
  end
```

## 5. Flujo principal

1. El DJ encuentra una fila de preset/obra y solicita preescucha con botón, hover sostenido o gesto secundario.
2. UI crea el audio de muestra y lo pasa al ViewModel.
3. El servicio reemplaza cualquier preescucha anterior y comprueba la coincidencia exacta del Cue configurado con la lista de salidas físicas.
4. El servicio carga un máximo de diez segundos en un motor nativo separado y abre playback-only sobre el ID Cue.
5. El audio sale por Cue; al fin del clip o al salir del hover el servicio para y libera motor y buffer.

## 6. Flujos alternativos y errores

- **Hover breve:** la demora de entrada se cancela al salir; no se inicia audio.
- **Muestra vacía/sample rate inválido:** se rechaza sin abrir dispositivo.
- **Cue no configurado o desconectado:** no hay fallback a master/default y no se reproduce.
- **Nuevo elemento:** la muestra en curso se detiene antes de iniciar la nueva.
- **Error de inicialización o playback:** el servicio libera el motor y registra el error.
- **Cargar en deck:** sigue por la ruta existente; preview no carga ni modifica el deck.

## 7. Criterios de calidad

La salida preview no captura micrófono y no comparte el stream del master. No hay loops de espera; un timer de evento detiene la ruta. Las pruebas de integración verifican ruta y ciclo de vida.
