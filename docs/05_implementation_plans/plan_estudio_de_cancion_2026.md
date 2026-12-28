# Plan de implementación: Estudio de canción y producción de primer nivel

## Metadatos del Plan

- **ID del Plan:** `PLAN-GLOBAL-ESTUDIO-2026-001`
- **Título de la Implementación:** `Estudio de canción, producción de primer nivel e IA por MCP`
- **Fase del Proyecto:** `Global, fases 0 a 5 de este plan`
- **Estado:** `Aprobado`
- **Fecha:** `2026-12-27`
- **ADR Relacionado:** [ADR-0364](../04_adrs/0364_produccion_primero_y_estudio_de_cancion.md)
- **Documento Funcional Base:** [Auditoría DOC-AUDIT-2026-004](../05_audits/2026-12-27_auditoria_integral_app_mcp_y_flujo.md) y [UC-873](../02_use_cases/873_uc_producir_cancion_con_instrumentos_virtuales.md)
- **Issues:** issue maestro [#1535](https://github.com/Nicolas11Leon/Tunner/issues/1535) y [backlog conciliado](backlog_estudio_de_cancion_2026.md)

---

## 1. Alcance y Objetivos de la Implementación

### 1.1 Objetivo Primario

Que una persona pueda producir en Tunner una canción completa, con calidad profesional y sin internet. Después, que una IA pueda producirla por MCP con las mismas herramientas.

El plan avanza en seis fases. Cada una termina con una prueba real en la aplicación, y los 33 módulos mejoran en paralelo.

```mermaid
timeline
    title Fases del plan
    Fase 0, Base confiable : qa en verde y protegida : Nada miente y nada se pierde
    Fase 1, Núcleo común : Teoría musical correcta : Dos idiomas y un solo estilo
    Fase 2, Estudio de canción : Primer hito, una canción completa
    Fase 3, Primer nivel : Grabación, MIDI, automatización y plugins
    Fase 4, IA por MCP : La IA produce la misma canción
    Fase 5, Lanzamiento : Cinco plataformas y músicos reales
```

### 1.2 Límites del Alcance

**Incluido:**

- Los 90 issues nuevos de este plan y los 213 ya abiertos de los backlogs [#1269](https://github.com/Nicolas11Leon/Tunner/issues/1269) y [#1500](https://github.com/Nicolas11Leon/Tunner/issues/1500) y de la línea DSP.
- El flujo de trabajo: protección de `qa`, CI y documentación de cada etapa.

**Excluido:**

- Borrar funciones existentes. Lo que no aparece en modo Simple sigue disponible en modo Pro.
- Cuentas de usuario, servidores propios y sincronización en la nube.
- La generación directa de audio con IA, que se decide en la fase 5 ([EST-086](backlog_estudio_de_cancion_2026.md#est-086)).

---

## 2. Drivers, Killers y Trade-offs

### 2.1 Drivers

| Driver | Evidencia | Consecuencia en el plan |
|---|---|---|
| La producción es la prioridad | Decisión del creador del 27 de diciembre de 2026 | El primer hito es una canción, no un módulo |
| Los fallos vuelven | 56 de los últimos 60 PR fusionados con alguna comprobación en rojo | La fase 0 arregla el proceso antes que las pantallas |
| La IA necesita fundamento | El lector de cifrados acierta 3 de 27 acordes | La teoría se corrige antes de construir encima |
| Todos los módulos cuentan | Decisión del creador | Cinco carriles avanzan a la vez y cierran juntos cada fase |
| Todo se documenta | Decisión del creador | Un expediente por issue, comprobado en CI |
| Hay trabajo hecho sin conectar | 70 piezas terminadas que la app no usa | Cada épica empieza por revisar los anexos de la auditoría |

### 2.2 Killers

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| Demasiados frentes abiertos para un solo mantenedor | Más de cinco issues en curso | No se empieza otro hasta cerrar uno |
| Volver a fusionar en rojo «solo por esta vez» | Alguien propone desactivar la protección | Se corrige el fallo o se revierte el cambio que lo causó |
| El modelo de canción rompe proyectos existentes | Un proyecto de prueba antiguo cambia al abrirse | Se detiene la fase 2 hasta que el migrador lo resuelva |
| La documentación crece y nadie la lee | Expedientes copiados unos de otros | Se acorta la plantilla, no la exigencia |
| Se añaden funciones antes de cerrar la fase | Un PR no corresponde a ningún issue de la fase activa | Pasa al backlog de la fase que le toque |

### 2.3 Trade-offs aceptados

| Decisión | Se gana | Se pierde |
|---|---|---|
| Reparar proceso y teoría antes de la pantalla nueva | Cada mejora posterior se mantiene | El cambio más visible llega en la fase 2 |
| Todos los módulos a la vez | Ninguno queda abandonado | Cada fase tarda más en cerrarse |
| Un modelo de canción nuevo con adaptadores | Los módulos actuales siguen funcionando | Durante un tiempo conviven dos modelos |
| La IA después de la producción | La IA trabaja sobre un estudio de calidad | La función más llamativa espera |
| Plugins solo en escritorio | Compatibilidad con lo que ya usan los productores | El móvil depende de los instrumentos propios |

### 2.4 Valor y esfuerzo de cada épica

La posición es una estimación inicial para ordenar el trabajo, no una medición.

```mermaid
quadrantChart
    title Valor para el usuario frente a esfuerzo
    x-axis Menos esfuerzo --> Más esfuerzo
    y-axis Menos valor --> Más valor
    quadrant-1 Apuestas principales
    quadrant-2 Hacer cuanto antes
    quadrant-3 Aprovechar huecos
    quadrant-4 Dividir en partes
    "E1 Flujo de trabajo": [0.20, 0.66]
    "E2 Nada miente": [0.34, 0.79]
    "E3 Núcleo musical": [0.45, 0.71]
    "E4 Interfaz común": [0.60, 0.61]
    "E5 Estudio de canción": [0.80, 0.90]
    "E6 Sonido y exportación": [0.62, 0.78]
    "E7 Primer nivel": [0.88, 0.70]
    "E8 IA por MCP": [0.74, 0.84]
    "E9 Arquitectura": [0.55, 0.38]
    "E10 Lanzamiento": [0.40, 0.55]
```

---

## 3. Cómo se trabaja

### 3.1 Ciclo de cada issue

Cada etapa se documenta antes de pasar a la siguiente. Todo queda en el expediente del issue, según la [plantilla de expediente](../templates/plantilla_expediente_issue.md).

```mermaid
stateDiagram-v2
    state "Análisis" as Analisis
    state "Implementación" as Implementacion
    state "Revisión" as Revision
    [*] --> Backlog
    Backlog --> Plan: se elige el issue
    Plan --> Analisis: plan escrito
    Analisis --> Implementacion: análisis, trade-offs y diagramas escritos
    Implementacion --> Pruebas: cambios anotados
    Pruebas --> Arreglos: algo falla
    Arreglos --> Pruebas: fallo y causa escritos
    Pruebas --> Revision: resultados escritos
    Revision --> Arreglos: se piden cambios
    Revision --> Fusionado: CI en verde
    Fusionado --> Cerrado: comprobado en la app
    Fusionado --> Arreglos: falla en la app
    Cerrado --> [*]
```

| Etapa | Qué se escribe | Quién lo comprueba |
|---|---|---|
| Plan | Problema, cambio, límites y criterios de «Hecho cuando» | El mantenedor |
| Análisis | Causa, drivers, killers, alternativas con sus trade-offs y diagramas | El mantenedor |
| Implementación | Qué se cambió, qué fue distinto al plan y cómo volver atrás | La revisión del PR |
| Pruebas | Resultados antes y después, y uso real en la app | CI y una persona |
| Arreglos | Fallo, causa, solución y prueba que evita que vuelva | CI y una persona |

Las épicas llevan además sus propios documentos: documento técnico, casos de uso, ADR y plan, según la [plantilla de épica](../templates/plantilla_epica.md).

### 3.2 Ramas y PR

```mermaid
%%{init: {'gitGraph': {'mainBranchName': 'qa'}}}%%
gitGraph
    commit id: "qa en verde"
    branch est-022-acordes
    commit id: "docs: plan"
    commit id: "docs: análisis"
    commit id: "feat: lector nuevo"
    commit id: "test: corpus"
    commit id: "docs: resultados"
    checkout qa
    merge est-022-acordes id: "PR con CI en verde"
    commit id: "siguiente issue"
```

1. Un issue, una rama desde `qa` y un PR hacia `qa`.
2. El expediente viaja en el mismo PR que el código.
3. Solo se fusiona un PR cada vez, con CI en verde sobre la última versión de `qa`.
4. `main` recibe versiones publicadas, siempre desde `qa` y solo por decisión del mantenedor.

### 3.3 Carriles

Todos los módulos avanzan a la vez, repartidos en cinco carriles. Cada carril tiene **un issue activo como máximo**, y una fase se cierra cuando los cinco cumplen su parte.

En GitHub, cada fase es un hito que empieza por «EST Fase» y cada carril es una etiqueta, como `carril:produccion`.

```mermaid
mindmap
  root((Tunner))
    Producción
      Instrumentos y sonido
      Línea de tiempo y Bóveda
      Mezcla y rack
      Grabación y AutoTune
      Proyectos
    Notación
      Partitura y editor
      Importar y exportar
      Biblioteca
      Transcripción
    DJ
      Consola DJ
    Práctica y aprendizaje
      Afinador, metrónomo y dron
      Acordes y laboratorio
      Oído, ejercicios y lecciones
      Perfiles e informes
    Plataforma
      Navegación y espacios
      Ajustes y primer arranque
      CI, documentación y rendimiento
```

---

## 4. Arquitectura de destino

Los nombres de esta sección son una propuesta. Los fija el ADR de cada épica.

### 4.1 Contexto

```mermaid
C4Context
    title Contexto de Tunner
    Person(musico, "Músico o productor", "Crea, edita, mezcla y exporta canciones")
    System(tunner, "Tunner", "Estudio de canción y herramientas. Funciona sin internet")
    System_Ext(ia, "Modelo de IA", "Opcional y con permiso. Única conexión a internet")
    System_Ext(audio, "Audio y MIDI del sistema", "Altavoces, micrófonos y teclados")
    System_Ext(otros, "Otros programas de música", "Abren WAV, MIDI y MusicXML")
    Rel(musico, tunner, "Produce")
    Rel(ia, tunner, "Pide cambios por MCP")
    Rel(tunner, audio, "Reproduce y graba")
    Rel(tunner, otros, "Exporta e importa")
    UpdateRelStyle(tunner, otros, $offsetX="-10", $offsetY="115")
    UpdateRelStyle(ia, tunner, $offsetX="-180", $offsetY="10")
    UpdateLayoutConfig($c4ShapeInRow="3", $c4BoundaryInRow="1")
```

### 4.2 Componentes

```mermaid
flowchart TB
    subgraph Presentacion ["Presentación"]
        EST["Estudio de canción"]
        VT["Línea de tiempo"]
        PR["Piano roll"]
        PA["Partitura"]
        MZ["Mezclador"]
        AS["Panel Asistente"]
        HE["Afinador, DJ, rack y práctica"]
    end
    subgraph Aplicacion ["Servicios de la canción"]
        SES["Sesión: proyecto abierto e historial"]
        TRA["Transporte"]
        EXP["Exportación"]
        MCP["Servidor MCP"]
    end
    subgraph Dominio ["Dominio, Dart puro"]
        CAN["Modelo de canción"]
        TEO["Teoría: tiempo, acordes y armonía"]
        VAL["Validador musical"]
    end
    subgraph Datos ["Datos y motor nativo"]
        ARC["Archivo .tunner"]
        MOT["Grafo de audio en C"]
        MID["Entrada MIDI"]
    end
    EST --> VT & PR & PA & MZ & AS
    VT & PR & PA & MZ --> SES
    HE --> SES
    AS --> MCP
    MCP --> SES
    SES --> CAN
    CAN --> TEO
    VAL --> TEO
    MCP --> VAL
    TRA --> MOT
    EST --> TRA
    EXP --> MOT
    SES --> ARC
    MID --> SES
```

### 4.3 Modelo de canción

```mermaid
classDiagram
    class SongProject {
        +String id
        +String title
        +int formatVersion
        +TempoMap tempo
    }
    class Track {
        <<abstract>>
        +String id
        +String name
    }
    class MidiTrack {
        +InstrumentRef instrument
    }
    class AudioTrack {
        +InputRef input
    }
    class Clip {
        <<abstract>>
        +Ticks start
        +Ticks length
    }
    class MidiClip
    class AudioClip {
        +AssetRef source
        +double gainDb
    }
    class Note {
        +Ticks start
        +Ticks length
        +SpelledPitch pitch
        +int velocity
    }
    class Section {
        +String name
        +Ticks start
        +Ticks length
    }
    class ChordEvent {
        +Ticks start
        +ChordSymbol symbol
    }
    class MixerChannel {
        +double volumeDb
        +double pan
    }
    class Effect
    class AutomationCurve

    SongProject "1" *-- "1..*" Track
    SongProject "1" *-- "*" Section
    SongProject "1" *-- "*" ChordEvent
    Track <|-- MidiTrack
    Track <|-- AudioTrack
    Track "1" *-- "*" Clip
    Track "1" *-- "1" MixerChannel
    Clip <|-- MidiClip
    Clip <|-- AudioClip
    MidiClip "1" *-- "*" Note
    MixerChannel "1" *-- "*" Effect
    MixerChannel "1" *-- "*" AutomationCurve
```

`Ticks` usa siempre 960 unidades por negra. Un compás de 4/4 mide 4 × 960 = 3.840 ticks. El valor 960 es divisible entre 2, 3, 4, 5, 6, 8, 10 y 12, por lo que tresillos, quintillos y semicorcheas caen en posiciones enteras.

### 4.4 Contenido del archivo `.tunner`

```mermaid
erDiagram
    PROJECT ||--|{ TRACK : contiene
    PROJECT ||--o{ SECTION : organiza
    PROJECT ||--o{ CHORD_EVENT : armoniza
    PROJECT ||--|{ TEMPO_CHANGE : marca
    PROJECT ||--o{ ASSET : incluye
    TRACK ||--o{ CLIP : coloca
    TRACK ||--|| MIXER_CHANNEL : suena_por
    CLIP ||--o{ NOTE : agrupa
    CLIP }o--o| ASSET : usa
    MIXER_CHANNEL ||--o{ EFFECT : aplica
    MIXER_CHANNEL ||--o{ AUTOMATION_POINT : varia
    PROJECT {
        string id
        int version_formato
        string titulo
    }
    ASSET {
        string ruta
        string sha256
        int duracion_muestras
    }
```

Los audios se guardan dentro del paquete con su huella SHA-256. Así se detecta un archivo ausente o cambiado al mover el proyecto ([#1509](https://github.com/Nicolas11Leon/Tunner/issues/1509)).

### 4.5 Estados del transporte

```mermaid
stateDiagram-v2
    state "Cuenta previa" as CuentaPrevia
    state "Sin audio" as SinAudio
    [*] --> Detenido
    Detenido --> CuentaPrevia: reproducir o grabar con cuenta
    Detenido --> Reproduciendo: reproducir
    CuentaPrevia --> Reproduciendo: termina la cuenta
    CuentaPrevia --> Grabando: termina la cuenta y hay pista armada
    CuentaPrevia --> Detenido: detener
    Reproduciendo --> Pausado: pausar
    Pausado --> Reproduciendo: continuar
    Reproduciendo --> Grabando: grabar
    Grabando --> Reproduciendo: dejar de grabar
    Reproduciendo --> SinAudio: se pierde el dispositivo
    Grabando --> SinAudio: se pierde el dispositivo y se guarda la toma
    SinAudio --> Detenido: reintentar
    Reproduciendo --> Detenido: detener
    Pausado --> Detenido: detener
```

### 4.6 Cómo trabaja la IA sobre la canción

```mermaid
sequenceDiagram
    autonumber
    actor M as Músico
    participant P as Panel Asistente
    participant IA as Modelo de IA, internet
    participant S as Servidor MCP, local
    participant C as Sesión de la canción
    participant V as Validador musical

    M->>P: «Haz el estribillo más alegre»
    P->>M: Primera vez: qué datos se envían y a quién
    M-->>P: Acepta
    P->>IA: Petición y resumen de la canción
    IA->>S: Pide leer secciones y acordes
    S->>C: Lee
    C-->>IA: Datos de la canción abierta
    IA->>S: Propone nuevos acordes y notas
    S->>V: Comprueba compás, tesitura y voces
    alt Es correcto
        V-->>S: Sin errores
        S->>C: Aplica como una sola acción
        C-->>M: Cambios marcados en el estudio
    else Tiene errores
        V-->>IA: Compás, voces y regla incumplida
        IA->>S: Corrige y vuelve a proponer
    end
    M->>C: Escucha, conserva o deshace
```

### 4.7 Requisitos y prueba que los cubre

```mermaid
requirementDiagram
    requirement sin_internet {
        id: R1
        text: "Lo esencial funciona sin conexión"
        risk: high
        verifymethod: test
    }
    requirement misma_musica {
        id: R2
        text: "Lo exportado suena como lo escuchado"
        risk: high
        verifymethod: test
    }
    requirement datos_seguros {
        id: R3
        text: "Un cierre forzado no pierde el proyecto"
        risk: high
        verifymethod: demonstration
    }
    element estudio {
        type: "Ventana y sesión"
    }
    element grafo {
        type: "Motor de audio"
    }
    estudio - satisfies -> sin_internet
    estudio - satisfies -> datos_seguros
    grafo - satisfies -> misma_musica
```

---

## 5. Experiencia de uso

### 5.1 La ventana del Estudio de canción

```text
+--------------------------------------------------------------------+
| Mi canción       [<<] [Reproducir] [Grabar]      100 BPM   4/4     |
+-------------+--------------------------------------+---------------+
| Pistas      | Intro | Estrofa     | Estribillo     | Asistente     |
| Batería     | [===] [===========] [==============] |               |
| Bajo        |       [===========] [==============] | «Haz el       |
| Acordes     | [===] [===========] [==============] |  estribillo   |
| Melodía     |       [===========] [==============] |  más alegre»  |
| + Pista     |                                      |               |
+-------------+--------------------------------------+               |
| Editor:  Piano roll | Partitura | Mezcla           |               |
| Notas de la pista elegida                          | [Aplicar]     |
+----------------------------------------------------+---------------+
```

En el móvil, la misma canción se trabaja por pasos: pistas, editor y mezcla, con el transporte siempre visible.

### 5.2 Recorrido de una persona nueva

| Paso | Hoy | Al cerrar la fase 2 |
|---|---|---|
| Abrir la app | Prueba el sonido y llega a un inicio con datos técnicos | Elige idioma, prueba el sonido y encuentra «Nueva canción» |
| Crear la canción | Solo puede crear una partitura en blanco, sin instrumentos ni pistas | La crea desde una plantilla en tres pasos o menos |
| Escribir batería y bajo | Nota a nota en la partitura; los ritmos automáticos quedan mal repartidos | Los escribe en el piano roll y los repite por secciones |
| Añadir acordes | La mayoría de los cifrados da notas incorrectas | Escribe el cifrado y elige cómo se reparten las notas |
| Escribir la melodía | Trabaja compás a compás | Usa la partitura completa o el piano roll |
| Mezclar | Encuentra dos ventanas de mezcla distintas | Usa un panel con niveles reales |
| Exportar | Obtiene pistas inventadas, y un MIDI y un MusicXML solo con la melodía | Obtiene máster estéreo, pistas separadas, MIDI y MusicXML |

### 5.3 Qué pasa con cada módulo

| Módulo | Carril | Papel en el nuevo Tunner |
|---|---|---|
| `audio_synthesizer` | Producción | Se integra: instrumentos de las pistas |
| `harmony_chords` | Producción | Se integra: acordes, armonización y ritmos |
| `instrument` | Producción | Se integra: teclado, mástil y otros para tocar una pista |
| `media_vault` | Producción | Se integra: línea de tiempo y archivos |
| `mixer` | Producción | Se integra: panel de mezcla |
| `modular_rack` | Producción | Se integra: efectos de cada pista |
| `persistence` | Producción | Se integra: guardado y recuperación |
| `practice_recorder` | Producción | Se integra: grabación por capas |
| `project_format` | Producción | Se integra: formato único `.tunner` |
| `vocal_autotune` | Producción | Herramienta de la pista de voz |
| `score_editor` | Notación | Se integra: edición en la partitura |
| `sheet_music` | Notación | Se integra: vista de partitura |
| `song_library` | Notación | Se integra: canciones y plantillas |
| `transcription` | Notación | Herramienta: convierte audio o tarareo en pista |
| `universal_importer` | Notación | Se integra: importar y exportar |
| `dj_console` | DJ | Espacio propio: mezcla canciones terminadas |
| `acoustic_lab` | Práctica y aprendizaje | Herramienta: analiza una pista o el micrófono |
| `chord_analyzer` | Práctica y aprendizaje | Herramienta: envía acordes a la pista de acordes |
| `drone` | Práctica y aprendizaje | Herramienta de estudio |
| `ear_training` | Práctica y aprendizaje | Espacio Aprender |
| `exercise_generator` | Práctica y aprendizaje | Espacio Aprender: abre ejercicios como canción |
| `guided_lessons` | Práctica y aprendizaje | Espacio Aprender |
| `harmonic_tutor` | Práctica y aprendizaje | Espacio Aprender |
| `metronome` | Práctica y aprendizaje | Se integra en el transporte: clic y cuenta previa |
| `pedagogy` | Práctica y aprendizaje | Espacio Aprender |
| `pedagogy_profiles` | Práctica y aprendizaje | Espacio Aprender: perfiles |
| `pedagogy_report` | Práctica y aprendizaje | Espacio Aprender: informes |
| `practice_evaluator` | Práctica y aprendizaje | Espacio Aprender: evalúa lo que toca el usuario |
| `tuner` | Práctica y aprendizaje | Herramienta: se abre desde una pista de audio |
| `audio_onboarding` | Plataforma | Primer arranque: elegir y probar el audio |
| `customization` | Plataforma | Ajustes: temas |
| `navigation` | Plataforma | Se rehace alrededor del estudio |
| `workspaces` | Plataforma | Se rehace: disposición de los paneles |

---

## 6. Fases

Cada fase tiene una puerta de salida. No se empieza la siguiente hasta cumplirla en los cinco carriles.

```mermaid
flowchart TB
    F0["Fase 0: base confiable"] -->|"Diez fusiones en verde y cero datos falsos"| F1["Fase 1: núcleo común"]
    F1 -->|"Obras de referencia correctas y 33 módulos en dos idiomas"| F2["Fase 2: Estudio de canción"]
    F2 -->|"UC-873 completo, sin ayuda"| F3["Fase 3: producción de primer nivel"]
    F3 -->|"Voz o guitarra grabada sobre la canción"| F4["Fase 4: la IA produce por MCP"]
    F4 -->|"La IA produce la misma canción"| F5["Fase 5: certificación y lanzamiento"]
```

### 6.0 Fase 0: base confiable

**Qué gana el usuario:** la app abre siempre, no pierde su trabajo y lo que muestra es cierto.

| Carril | Resultado de la fase |
|---|---|
| Producción | Las tomas y los proyectos no se pierden, la exportación no inventa pistas, y el cabezal y los medidores dicen la verdad |
| Notación | Desaparecen las melodías inventadas y los avisos de éxito falsos |
| DJ | El tempo, los efectos y las pistas separadas de los platos actúan sobre el sonido, y la grabación avisa si falla |
| Práctica y aprendizaje | El afinador oye cualquier instrumento, y ninguna herramienta muestra valores sin señal |
| Plataforma | `qa` en verde y protegida, documentación comprobada en CI, arranque sin depender del audio y una sola carpeta para los archivos |

**Issues nuevos (22):**

| Issue | GitHub | Carril | Prioridad | Título |
|---|---|---|---|---|
| [EST-013](backlog_estudio_de_cancion_2026.md#est-013) | [#1558](https://github.com/Nicolas11Leon/Tunner/issues/1558) | Producción | P0 | Que el MCP solo informe de lo que realmente hizo |
| [EST-014](backlog_estudio_de_cancion_2026.md#est-014) | [#1559](https://github.com/Nicolas11Leon/Tunner/issues/1559) | Producción | P0 | Dejar de inventar pistas al exportar |
| [EST-015](backlog_estudio_de_cancion_2026.md#est-015) | [#1560](https://github.com/Nicolas11Leon/Tunner/issues/1560) | Producción | P1 | Mostrar el nivel real en el medidor maestro |
| [EST-016](backlog_estudio_de_cancion_2026.md#est-016) | [#1561](https://github.com/Nicolas11Leon/Tunner/issues/1561) | Producción | P1 | Mostrar nota e instrumento reales en el rack |
| [EST-088](backlog_estudio_de_cancion_2026.md#est-088) | [#1638](https://github.com/Nicolas11Leon/Tunner/issues/1638) | DJ | P1 | Que el tempo y los efectos se oigan en los platos DJ |
| [EST-010](backlog_estudio_de_cancion_2026.md#est-010) | [#1555](https://github.com/Nicolas11Leon/Tunner/issues/1555) | Práctica y aprendizaje | P0 | Que el afinador escuche cualquier instrumento desde el primer uso |
| [EST-001](backlog_estudio_de_cancion_2026.md#est-001) | [#1546](https://github.com/Nicolas11Leon/Tunner/issues/1546) | Plataforma | P0 | Ejecutar la calidad estática aunque falle un grupo de pruebas |
| [EST-002](backlog_estudio_de_cancion_2026.md#est-002) | [#1547](https://github.com/Nicolas11Leon/Tunner/issues/1547) | Plataforma | P0 | Dejar de cancelar las verificaciones de `qa` |
| [EST-003](backlog_estudio_de_cancion_2026.md#est-003) | [#1548](https://github.com/Nicolas11Leon/Tunner/issues/1548) | Plataforma | P0 | Comprobar en CI que cada PR trae su documentación |
| [EST-004](backlog_estudio_de_cancion_2026.md#est-004) | [#1549](https://github.com/Nicolas11Leon/Tunner/issues/1549) | Plataforma | P0 | Comprobar en CI que lo nuevo se usa en la app |
| [EST-005](backlog_estudio_de_cancion_2026.md#est-005) | [#1550](https://github.com/Nicolas11Leon/Tunner/issues/1550) | Plataforma | P0 | Proteger `qa`: sin CI en verde no se fusiona |
| [EST-011](backlog_estudio_de_cancion_2026.md#est-011) | [#1556](https://github.com/Nicolas11Leon/Tunner/issues/1556) | Plataforma | P0 | Abrir la app aunque el audio del sistema no responda |
| [EST-012](backlog_estudio_de_cancion_2026.md#est-012) | [#1557](https://github.com/Nicolas11Leon/Tunner/issues/1557) | Plataforma | P0 | Una sola carpeta para los archivos del usuario |
| [EST-006](backlog_estudio_de_cancion_2026.md#est-006) | [#1551](https://github.com/Nicolas11Leon/Tunner/issues/1551) | Plataforma | P1 | Actualizar protocolo, plantillas y formularios al ciclo completo |
| [EST-007](backlog_estudio_de_cancion_2026.md#est-007) | [#1552](https://github.com/Nicolas11Leon/Tunner/issues/1552) | Plataforma | P1 | Ordenar `docs/`: numeración, estados, carpetas y enlaces |
| [EST-008](backlog_estudio_de_cancion_2026.md#est-008) | [#1553](https://github.com/Nicolas11Leon/Tunner/issues/1553) | Plataforma | P1 | Alinear la carta del producto con la visión y la licencia actuales |
| [EST-009](backlog_estudio_de_cancion_2026.md#est-009) | [#1554](https://github.com/Nicolas11Leon/Tunner/issues/1554) | Plataforma | P1 | Verificar en la app y cerrar los 11 issues ya fusionados |
| [EST-017](backlog_estudio_de_cancion_2026.md#est-017) | [#1562](https://github.com/Nicolas11Leon/Tunner/issues/1562) | Plataforma | P1 | Dejar de ocultar errores |
| [EST-018](backlog_estudio_de_cancion_2026.md#est-018) | [#1563](https://github.com/Nicolas11Leon/Tunner/issues/1563) | Plataforma | P1 | Recorrer en la app los módulos que la auditoría no probó |
| [EST-089](backlog_estudio_de_cancion_2026.md#est-089) | [#1639](https://github.com/Nicolas11Leon/Tunner/issues/1639) | Plataforma | P1 | Que la prueba de acordes no falle cuando CI va cargada |
| [EST-019](backlog_estudio_de_cancion_2026.md#est-019) | [#1564](https://github.com/Nicolas11Leon/Tunner/issues/1564) | Plataforma | P2 | Mostrar la versión instalada |
| [EST-090](backlog_estudio_de_cancion_2026.md#est-090) | [#1640](https://github.com/Nicolas11Leon/Tunner/issues/1640) | Plataforma | P2 | Dar el registrador de la sesión al resto de servicios |

**Issues ya abiertos (33):** 17 en Producción, 3 en Notación, 3 en DJ, 6 en Práctica y aprendizaje, 4 en Plataforma. Están listados en el [backlog](backlog_estudio_de_cancion_2026.md#fase-0).

**Puerta de salida:**

1. Diez fusiones seguidas a `qa` con CI en verde y expediente completo.
2. Ningún issue abierto por pérdida de datos o datos falsos.
3. Los 11 issues ya fusionados, comprobados en la app y cerrados.
4. Los 16 módulos que la auditoría no probó, recorridos en la app.

### 6.1 Fase 1: núcleo común

**Qué gana el usuario:** acordes, ritmos y archivos correctos, y una app que se lee bien en su idioma.

| Carril | Resultado de la fase |
|---|---|
| Producción | Ritmos completos, biblioteca de tomas, AutoTune ordenado y consola maestra clara |
| Notación | Tiempo, acordes, validación y exportaciones MIDI, MusicXML, PDF y ABC correctos |
| DJ | Un solo espacio de trabajo, con perfiles MIDI que se conservan |
| Práctica y aprendizaje | Metrónomo, dron y lecciones fáciles de alcanzar en modo Simple |
| Plataforma | Dos idiomas, iconos y paneles comunes, pruebas visuales y transporte separado del afinador |

**Issues nuevos (26):**

| Issue | GitHub | Carril | Prioridad | Título |
|---|---|---|---|---|
| [EST-023](backlog_estudio_de_cancion_2026.md#est-023) | [#1568](https://github.com/Nicolas11Leon/Tunner/issues/1568) | Producción | P0 | Bajo y batería que ocupen el compás completo |
| [EST-038](backlog_estudio_de_cancion_2026.md#est-038) | [#1583](https://github.com/Nicolas11Leon/Tunner/issues/1583) | Producción | P1 | Pase de interfaz: módulos de producción |
| [EST-020](backlog_estudio_de_cancion_2026.md#est-020) | [#1565](https://github.com/Nicolas11Leon/Tunner/issues/1565) | Notación | P0 | Canciones de referencia para probar el contenido musical |
| [EST-021](backlog_estudio_de_cancion_2026.md#est-021) | [#1566](https://github.com/Nicolas11Leon/Tunner/issues/1566) | Notación | P0 | Una sola unidad de tiempo en todo el código |
| [EST-022](backlog_estudio_de_cancion_2026.md#est-022) | [#1567](https://github.com/Nicolas11Leon/Tunner/issues/1567) | Notación | P0 | Reescribir el lector de cifrados de acordes |
| [EST-024](backlog_estudio_de_cancion_2026.md#est-024) | [#1569](https://github.com/Nicolas11Leon/Tunner/issues/1569) | Notación | P0 | Comprobar de verdad voces, ortografía y tesitura |
| [EST-025](backlog_estudio_de_cancion_2026.md#est-025) | [#1570](https://github.com/Nicolas11Leon/Tunner/issues/1570) | Notación | P1 | Un solo paquete de teoría musical |
| [EST-026](backlog_estudio_de_cancion_2026.md#est-026) | [#1571](https://github.com/Nicolas11Leon/Tunner/issues/1571) | Notación | P1 | Análisis armónico con grados y funciones |
| [EST-027](backlog_estudio_de_cancion_2026.md#est-027) | [#1572](https://github.com/Nicolas11Leon/Tunner/issues/1572) | Notación | P1 | MIDI con instrumentos, canales y nombres correctos |
| [EST-028](backlog_estudio_de_cancion_2026.md#est-028) | [#1573](https://github.com/Nicolas11Leon/Tunner/issues/1573) | Notación | P1 | MusicXML con una parte por instrumento |
| [EST-029](backlog_estudio_de_cancion_2026.md#est-029) | [#1574](https://github.com/Nicolas11Leon/Tunner/issues/1574) | Notación | P1 | PDF y ABC legibles y con autoría |
| [EST-039](backlog_estudio_de_cancion_2026.md#est-039) | [#1584](https://github.com/Nicolas11Leon/Tunner/issues/1584) | Notación | P1 | Pase de interfaz: módulos de notación |
| [EST-040](backlog_estudio_de_cancion_2026.md#est-040) | [#1585](https://github.com/Nicolas11Leon/Tunner/issues/1585) | DJ | P1 | Pase de interfaz: consola DJ |
| [EST-041](backlog_estudio_de_cancion_2026.md#est-041) | [#1586](https://github.com/Nicolas11Leon/Tunner/issues/1586) | Práctica y aprendizaje | P1 | Pase de interfaz: práctica y aprendizaje |
| [EST-030](backlog_estudio_de_cancion_2026.md#est-030) | [#1575](https://github.com/Nicolas11Leon/Tunner/issues/1575) | Plataforma | P0 | Sistema de traducción español e inglés |
| [EST-031](backlog_estudio_de_cancion_2026.md#est-031) | [#1576](https://github.com/Nicolas11Leon/Tunner/issues/1576) | Plataforma | P1 | Textos legibles: tamaño mínimo y contraste |
| [EST-032](backlog_estudio_de_cancion_2026.md#est-032) | [#1577](https://github.com/Nicolas11Leon/Tunner/issues/1577) | Plataforma | P1 | Un solo juego de iconos legibles |
| [EST-033](backlog_estudio_de_cancion_2026.md#est-033) | [#1578](https://github.com/Nicolas11Leon/Tunner/issues/1578) | Plataforma | P1 | Un solo patrón de paneles y diálogos |
| [EST-034](backlog_estudio_de_cancion_2026.md#est-034) | [#1579](https://github.com/Nicolas11Leon/Tunner/issues/1579) | Plataforma | P1 | Modo Simple y Pro en toda la app |
| [EST-035](backlog_estudio_de_cancion_2026.md#est-035) | [#1580](https://github.com/Nicolas11Leon/Tunner/issues/1580) | Plataforma | P1 | Decidir qué se conecta de las 70 piezas sin uso |
| [EST-036](backlog_estudio_de_cancion_2026.md#est-036) | [#1581](https://github.com/Nicolas11Leon/Tunner/issues/1581) | Plataforma | P1 | Pruebas visuales de las pantallas principales |
| [EST-037](backlog_estudio_de_cancion_2026.md#est-037) | [#1582](https://github.com/Nicolas11Leon/Tunner/issues/1582) | Plataforma | P1 | Accesibilidad básica: lector de pantalla, teclado y foco |
| [EST-042](backlog_estudio_de_cancion_2026.md#est-042) | [#1587](https://github.com/Nicolas11Leon/Tunner/issues/1587) | Plataforma | P1 | Pase de interfaz: inicio, navegación y ajustes |
| [EST-080](backlog_estudio_de_cancion_2026.md#est-080) | [#1625](https://github.com/Nicolas11Leon/Tunner/issues/1625) | Plataforma | P1 | Sacar la canción y el transporte de `TunerViewModel` |
| [EST-081](backlog_estudio_de_cancion_2026.md#est-081) | [#1626](https://github.com/Nicolas11Leon/Tunner/issues/1626) | Plataforma | P1 | Medir arranque, CPU, memoria y cortes de audio en CI |
| [EST-043](backlog_estudio_de_cancion_2026.md#est-043) | [#1588](https://github.com/Nicolas11Leon/Tunner/issues/1588) | Plataforma | P2 | Retirar marcas ajenas de textos y temas |

**Issues ya abiertos (49):** 12 en Producción, 3 en Notación, 3 en DJ, 13 en Práctica y aprendizaje, 18 en Plataforma. Están listados en el [backlog](backlog_estudio_de_cancion_2026.md#fase-1).

**Puerta de salida:**

1. Las diez obras de referencia pasan en todas las exportaciones y en el validador.
2. Los 33 módulos están en español e inglés, con modo Simple y sin textos menores de 12 píxeles.
3. Queda una sola unidad de tiempo y un solo paquete de teoría.

### 6.2 Fase 2: Estudio de canción, primer hito

**Qué gana el usuario:** puede producir una canción completa con instrumentos virtuales.

| Carril | Resultado de la fase |
|---|---|
| Producción | Proyecto único, ventana del estudio, piano roll, transporte, instrumentos, mezcla y exportación |
| Notación | Partitura completa que comparte notas con el piano roll, biblioteca unificada y canciones de ejemplo reales |
| DJ | Carga de canciones más clara y forma de onda en la que se puede saltar y marcar |
| Práctica y aprendizaje | Oído, ejercicios, acordes, tutor e informes con su versión Simple completa |
| Plataforma | Paneles del estudio, arrastrar y soltar, y una sesión larga sin cortes |

**Issues nuevos (16):**

| Issue | GitHub | Carril | Prioridad | Título |
|---|---|---|---|---|
| [EST-044](backlog_estudio_de_cancion_2026.md#est-044) | [#1589](https://github.com/Nicolas11Leon/Tunner/issues/1589) | Producción | P0 | Modelo único de canción y un solo formato `.tunner` |
| [EST-045](backlog_estudio_de_cancion_2026.md#est-045) | [#1590](https://github.com/Nicolas11Leon/Tunner/issues/1590) | Producción | P0 | Ventana del Estudio de canción |
| [EST-046](backlog_estudio_de_cancion_2026.md#est-046) | [#1591](https://github.com/Nicolas11Leon/Tunner/issues/1591) | Producción | P0 | Piano roll |
| [EST-048](backlog_estudio_de_cancion_2026.md#est-048) | [#1593](https://github.com/Nicolas11Leon/Tunner/issues/1593) | Producción | P0 | Un solo transporte para toda la canción |
| [EST-051](backlog_estudio_de_cancion_2026.md#est-051) | [#1596](https://github.com/Nicolas11Leon/Tunner/issues/1596) | Producción | P0 | Deshacer, autoguardado y recuperación del proyecto |
| [EST-053](backlog_estudio_de_cancion_2026.md#est-053) | [#1598](https://github.com/Nicolas11Leon/Tunner/issues/1598) | Producción | P0 | Prueba de cierre: producir una canción completa |
| [EST-054](backlog_estudio_de_cancion_2026.md#est-054) | [#1599](https://github.com/Nicolas11Leon/Tunner/issues/1599) | Producción | P0 | Un solo grafo de audio para escuchar y exportar |
| [EST-055](backlog_estudio_de_cancion_2026.md#est-055) | [#1600](https://github.com/Nicolas11Leon/Tunner/issues/1600) | Producción | P0 | Banco de instrumentos de calidad con licencia compatible |
| [EST-056](backlog_estudio_de_cancion_2026.md#est-056) | [#1601](https://github.com/Nicolas11Leon/Tunner/issues/1601) | Producción | P0 | Elegir un instrumento por pista y que suene |
| [EST-057](backlog_estudio_de_cancion_2026.md#est-057) | [#1602](https://github.com/Nicolas11Leon/Tunner/issues/1602) | Producción | P0 | Máster estéreo y pistas separadas reales |
| [EST-049](backlog_estudio_de_cancion_2026.md#est-049) | [#1594](https://github.com/Nicolas11Leon/Tunner/issues/1594) | Producción | P1 | Crear una canción desde cero o desde plantilla |
| [EST-050](backlog_estudio_de_cancion_2026.md#est-050) | [#1595](https://github.com/Nicolas11Leon/Tunner/issues/1595) | Producción | P1 | Secciones y pista de acordes |
| [EST-058](backlog_estudio_de_cancion_2026.md#est-058) | [#1603](https://github.com/Nicolas11Leon/Tunner/issues/1603) | Producción | P1 | Volumen final medido y controlado |
| [EST-047](backlog_estudio_de_cancion_2026.md#est-047) | [#1592](https://github.com/Nicolas11Leon/Tunner/issues/1592) | Notación | P0 | Partitura completa y piano roll sobre las mismas notas |
| [EST-052](backlog_estudio_de_cancion_2026.md#est-052) | [#1597](https://github.com/Nicolas11Leon/Tunner/issues/1597) | Notación | P1 | Canciones de ejemplo completas |
| [EST-082](backlog_estudio_de_cancion_2026.md#est-082) | [#1627](https://github.com/Nicolas11Leon/Tunner/issues/1627) | Plataforma | P2 | Dividir los 26 archivos de más de 700 líneas |

**Issues ya abiertos (75):** 24 en Producción, 12 en Notación, 3 en DJ, 20 en Práctica y aprendizaje, 16 en Plataforma. Están listados en el [backlog](backlog_estudio_de_cancion_2026.md#fase-2).

**Puerta de salida:** [EST-053](backlog_estudio_de_cancion_2026.md#est-053). El [UC-873](../02_use_cases/873_uc_producir_cancion_con_instrumentos_virtuales.md) se completa sin ayuda, sin fallos y sin internet.

### 6.3 Fase 3: producción de primer nivel, segundo hito

**Qué gana el usuario:** graba voz o guitarra, toca con su teclado y amplía Tunner con sus plugins.

| Carril | Resultado de la fase |
|---|---|
| Producción | MIDI real, grabación alineada, automatización, efectos, sampler, edición de audio y plugins en escritorio |
| Notación | Tablatura, letra, cifrados y vista previa de impresión conectados; transcripción fiable |
| DJ | Controladores MIDI reales y salida de escucha previa medida |
| Práctica y aprendizaje | Funciones avanzadas de cada herramienta, en modo Pro |
| Plataforma | Temas avanzados y cierre de los pendientes de interfaz |

**Issues nuevos (11):**

| Issue | GitHub | Carril | Prioridad | Título |
|---|---|---|---|---|
| [EST-059](backlog_estudio_de_cancion_2026.md#est-059) | [#1604](https://github.com/Nicolas11Leon/Tunner/issues/1604) | Producción | P0 | Teclados y controladores MIDI en toda la app |
| [EST-060](backlog_estudio_de_cancion_2026.md#est-060) | [#1605](https://github.com/Nicolas11Leon/Tunner/issues/1605) | Producción | P0 | Compensar la latencia al grabar por capas |
| [EST-069](backlog_estudio_de_cancion_2026.md#est-069) | [#1614](https://github.com/Nicolas11Leon/Tunner/issues/1614) | Producción | P0 | Prueba de cierre: voz o guitarra sobre la canción |
| [EST-061](backlog_estudio_de_cancion_2026.md#est-061) | [#1606](https://github.com/Nicolas11Leon/Tunner/issues/1606) | Producción | P1 | Automatización de volumen, panorama y efectos |
| [EST-062](backlog_estudio_de_cancion_2026.md#est-062) | [#1607](https://github.com/Nicolas11Leon/Tunner/issues/1607) | Producción | P1 | Efectos por pista y buses de envío |
| [EST-063](backlog_estudio_de_cancion_2026.md#est-063) | [#1608](https://github.com/Nicolas11Leon/Tunner/issues/1608) | Producción | P1 | Compensar la latencia de los efectos |
| [EST-064](backlog_estudio_de_cancion_2026.md#est-064) | [#1609](https://github.com/Nicolas11Leon/Tunner/issues/1609) | Producción | P1 | Sampler y secuenciador por pasos |
| [EST-065](backlog_estudio_de_cancion_2026.md#est-065) | [#1610](https://github.com/Nicolas11Leon/Tunner/issues/1610) | Producción | P1 | Edición de audio en los clips |
| [EST-066](backlog_estudio_de_cancion_2026.md#est-066) | [#1611](https://github.com/Nicolas11Leon/Tunner/issues/1611) | Producción | P1 | Investigar la carga de plugins CLAP y VST3 |
| [EST-067](backlog_estudio_de_cancion_2026.md#est-067) | [#1612](https://github.com/Nicolas11Leon/Tunner/issues/1612) | Producción | P1 | Cargar plugins de terceros en escritorio |
| [EST-068](backlog_estudio_de_cancion_2026.md#est-068) | [#1613](https://github.com/Nicolas11Leon/Tunner/issues/1613) | Producción | P2 | Congelar pistas para ahorrar CPU |

**Issues ya abiertos (44):** 17 en Producción, 9 en Notación, 4 en DJ, 11 en Práctica y aprendizaje, 3 en Plataforma. Están listados en el [backlog](backlog_estudio_de_cancion_2026.md#fase-3).

**Puerta de salida:** [EST-069](backlog_estudio_de_cancion_2026.md#est-069). Una toma real queda grabada, corregida, mezclada y exportada sobre la canción del primer hito.

### 6.4 Fase 4: la IA produce por MCP, tercer hito

**Qué gana el usuario:** pide una canción con sus palabras y la recibe escrita en el estudio, lista para editar.

| Carril | Resultado de la fase |
|---|---|
| Producción | La IA maneja la canción abierta con las mismas herramientas que una persona |
| Notación | Evaluación musical de cada versión y tarareo convertido en pista |
| DJ | La IA prepara una mezcla con canciones del usuario |
| Práctica y aprendizaje | La IA crea una rutina de práctica a partir de una canción |
| Plataforma | Guía de conexión en dos idiomas |

**Issues nuevos (10):**

| Issue | GitHub | Carril | Prioridad | Título |
|---|---|---|---|---|
| [EST-070](backlog_estudio_de_cancion_2026.md#est-070) | [#1615](https://github.com/Nicolas11Leon/Tunner/issues/1615) | Producción | P0 | La IA trabaja sobre la canción abierta |
| [EST-071](backlog_estudio_de_cancion_2026.md#est-071) | [#1616](https://github.com/Nicolas11Leon/Tunner/issues/1616) | Producción | P0 | Herramientas MCP de producción |
| [EST-073](backlog_estudio_de_cancion_2026.md#est-073) | [#1618](https://github.com/Nicolas11Leon/Tunner/issues/1618) | Producción | P0 | Panel Asistente con permiso explícito |
| [EST-079](backlog_estudio_de_cancion_2026.md#est-079) | [#1624](https://github.com/Nicolas11Leon/Tunner/issues/1624) | Producción | P0 | Prueba de cierre: la IA produce la canción del primer hito |
| [EST-072](backlog_estudio_de_cancion_2026.md#est-072) | [#1617](https://github.com/Nicolas11Leon/Tunner/issues/1617) | Producción | P1 | Un solo servidor MCP con conjuntos pequeños por tarea |
| [EST-074](backlog_estudio_de_cancion_2026.md#est-074) | [#1619](https://github.com/Nicolas11Leon/Tunner/issues/1619) | Notación | P0 | Evaluación musical de lo que compone la IA |
| [EST-075](backlog_estudio_de_cancion_2026.md#est-075) | [#1620](https://github.com/Nicolas11Leon/Tunner/issues/1620) | Notación | P1 | De tarareo a melodía editable |
| [EST-077](backlog_estudio_de_cancion_2026.md#est-077) | [#1622](https://github.com/Nicolas11Leon/Tunner/issues/1622) | DJ | P2 | La IA prepara una mezcla DJ |
| [EST-078](backlog_estudio_de_cancion_2026.md#est-078) | [#1623](https://github.com/Nicolas11Leon/Tunner/issues/1623) | Práctica y aprendizaje | P2 | La IA crea una rutina de práctica |
| [EST-076](backlog_estudio_de_cancion_2026.md#est-076) | [#1621](https://github.com/Nicolas11Leon/Tunner/issues/1621) | Plataforma | P1 | Guía para conectar asistentes de IA |

**Issues ya abiertos (1):** 1 en Notación. Está listado en el [backlog](backlog_estudio_de_cancion_2026.md#fase-4).

**Puerta de salida:** [EST-079](backlog_estudio_de_cancion_2026.md#est-079). La IA produce la canción del UC-873 y pasa las mismas comprobaciones que la hecha a mano.

### 6.5 Fase 5: certificación y lanzamiento

**Qué gana el usuario:** instala Tunner en su equipo, lo entiende y produce con él.

En esta fase los cinco carriles comparten el mismo resultado: todos sus módulos pasan la certificación en cada plataforma.

**Issues nuevos (5):**

| Issue | GitHub | Carril | Prioridad | Título |
|---|---|---|---|---|
| [EST-086](backlog_estudio_de_cancion_2026.md#est-086) | [#1631](https://github.com/Nicolas11Leon/Tunner/issues/1631) | Producción | P2 | Decidir la generación directa de audio con IA |
| [EST-083](backlog_estudio_de_cancion_2026.md#est-083) | [#1628](https://github.com/Nicolas11Leon/Tunner/issues/1628) | Plataforma | P1 | Certificar las cinco plataformas |
| [EST-084](backlog_estudio_de_cancion_2026.md#est-084) | [#1629](https://github.com/Nicolas11Leon/Tunner/issues/1629) | Plataforma | P1 | Prueba con músicos reales |
| [EST-085](backlog_estudio_de_cancion_2026.md#est-085) | [#1630](https://github.com/Nicolas11Leon/Tunner/issues/1630) | Plataforma | P1 | Manual de usuario en dos idiomas |
| [EST-087](backlog_estudio_de_cancion_2026.md#est-087) | [#1632](https://github.com/Nicolas11Leon/Tunner/issues/1632) | Plataforma | P2 | Abrir el proyecto a colaboradores |

**Puerta de salida:** cada plataforma publicada completa el UC-873 en un equipo real, y al menos cinco músicos ajenos al proyecto producen una canción sin ayuda.

---

## 7. Análisis de Dependencias y Tecnologías

| Tecnología | Uso | Estado |
|---|---|---|
| Flutter 3.41.9 y Dart 3.11.5 | App y servidor MCP | En uso; se actualizan solo entre fases |
| Motor propio en C sobre miniaudio | Reproducción, grabación y exportación | En uso; se amplía en [EST-054](backlog_estudio_de_cancion_2026.md#est-054) |
| `flutter_localizations` y archivos ARB | Español e inglés | Por añadir en [EST-030](backlog_estudio_de_cancion_2026.md#est-030); forma parte de Flutter |
| Entrada MIDI del sistema | Teclados y controladores | Por elegir en [EST-059](backlog_estudio_de_cancion_2026.md#est-059), con ADR |
| Banco de sonidos | Instrumentos de la canción | Por elegir en [EST-055](backlog_estudio_de_cancion_2026.md#est-055), con ADR |
| CLAP y VST3 | Plugins de terceros | Por investigar en [EST-066](backlog_estudio_de_cancion_2026.md#est-066); hay que confirmar sus licencias |

**¿Introduce dependencias nativas o FFI?** Sí: la entrada MIDI y los plugins. Cada una lleva investigación previa y ADR.

**¿Afecta al hilo principal de Flutter?** Lo descarga: el arranque del audio sale de él ([EST-011](backlog_estudio_de_cancion_2026.md#est-011)), y el dibujo del piano roll se limita a lo visible ([EST-046](backlog_estudio_de_cancion_2026.md#est-046)).

---

## 8. Estrategia de Rollback

- **Por issue:** cada PR se puede revertir solo. El expediente explica cómo.
- **Por fase:** al cerrar cada puerta se marca una versión. Si la fase siguiente rompe algo que no se puede corregir pronto, se vuelve a esa versión.
- **Por proyecto del usuario:** antes de convertir un proyecto a un formato nuevo se guarda una copia intacta del original.
- **Por función:** la ventana del estudio se puede activar o desactivar desde los ajustes hasta cerrar la fase 2, de modo que siempre exista el camino anterior.

---

## 9. Criterios de Aceptación (Definition of Done)

### De cada issue

- [ ] Se cumplen todos los puntos de «Hecho cuando».
- [ ] El expediente está completo: plan, análisis, implementación, pruebas y arreglos.
- [ ] Hay ADR si cambia la arquitectura, y caso de uso si añade una función.
- [ ] Las pruebas comprueban el contenido, no solo la ausencia de errores.
- [ ] CI está en verde y el código sigue las reglas de `AGENTS.md`.
- [ ] La función se alcanza desde la app, y una persona la ha usado allí.
- [ ] Los textos están en español e inglés.

### De cada fase

- [ ] La puerta de salida se cumple en los cinco carriles.
- [ ] No queda abierto ningún issue P0 de la fase.
- [ ] El mantenedor ha usado la app durante el recorrido de cierre y lo aprueba.
- [ ] Se publica una versión y se actualizan la auditoría y el backlog.

---

## 10. Primeros pasos

Orden propuesto para arrancar la fase 0:

1. **Volver a verde:** [#1530](https://github.com/Nicolas11Leon/Tunner/issues/1530) (iconos), [#1531](https://github.com/Nicolas11Leon/Tunner/issues/1531) (registrador), [#1529](https://github.com/Nicolas11Leon/Tunner/issues/1529) (captura del afinador) y [#1523](https://github.com/Nicolas11Leon/Tunner/issues/1523) (mezcla continua de DJ). Después, [EST-089](backlog_estudio_de_cancion_2026.md#est-089) (prueba de acordes), que aún falla de vez en cuando.
2. **Que CI lo muestre todo:** [EST-001](backlog_estudio_de_cancion_2026.md#est-001) y [EST-002](backlog_estudio_de_cancion_2026.md#est-002).
3. **Que se compruebe la documentación y el uso en la app:** [EST-006](backlog_estudio_de_cancion_2026.md#est-006), [EST-003](backlog_estudio_de_cancion_2026.md#est-003) y [EST-004](backlog_estudio_de_cancion_2026.md#est-004).
4. **Cerrar la puerta:** [EST-005](backlog_estudio_de_cancion_2026.md#est-005).
5. **Un primer issue por carril, ya en paralelo:** [#1507](https://github.com/Nicolas11Leon/Tunner/issues/1507) en Producción, [#1438](https://github.com/Nicolas11Leon/Tunner/issues/1438) en Notación, [#1399](https://github.com/Nicolas11Leon/Tunner/issues/1399) en DJ, [EST-010](backlog_estudio_de_cancion_2026.md#est-010) en Práctica y [EST-012](backlog_estudio_de_cancion_2026.md#est-012) en Plataforma.
