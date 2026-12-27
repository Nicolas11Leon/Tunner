# UC-873: Producir una canción con instrumentos virtuales

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-873-PRODUCIR-CANCION-INSTRUMENTOS-VIRTUALES`
- **Nombre Canónico:** `Producir una canción con instrumentos virtuales`
- **Fase Asociada:** `Fase 2 del plan PLAN-GLOBAL-ESTUDIO-2026-001`
- **Actor Principal:** `Músico o productor`
- **Actores Secundarios:** `Motor de audio, sistema de archivos y, desde la fase 4, asistente de IA`
- **Estado:** `Approved`
- **Decisión relacionada:** [ADR-0364](../04_adrs/0364_produccion_primero_y_estudio_de_cancion.md)

---

## 1. Descripción Breve y Propósito

Una persona crea en Tunner una canción completa con batería, bajo, acordes y melodía, la mezcla y la exporta, sin salir del Estudio de canción y sin internet.

Este caso de uso es la prueba que cierra el primer hito. También es la vara de medir de la fase 4: la IA tendrá que producir la misma canción por MCP y pasar las mismas comprobaciones.

### Canción de referencia

| Dato | Valor |
|---|---|
| Tempo y compás | 100 BPM, 4/4 |
| Tonalidad | La menor |
| Estructura | Introducción (4 compases), estrofa (8), estribillo (8), estrofa (8) y final (4): 32 compases |
| Duración | 76,8 segundos: 32 compases × 4 pulsos × 60 ÷ 100 |
| Pistas | Batería, bajo, acordes y melodía, cada una con su instrumento |

---

## 2. Diagrama de Caso de Uso

```mermaid
flowchart LR
    M((Músico))
    IA((Asistente de IA, fase 4))
    subgraph Tunner ["Sistema Tunner, en el equipo del usuario"]
        UC(["UC-873: Producir una canción"])
        A(["Crear proyecto y pistas"])
        B(["Escribir en piano roll o partitura"])
        C(["Organizar secciones"])
        D(["Mezclar"])
        E(["Exportar"])
        F(["Guardar y recuperar"])
    end
    M --> UC
    IA -.-> UC
    UC --> A
    UC --> B
    UC --> C
    UC --> D
    UC --> E
    UC --> F
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones

1. Tunner está instalado con sus ajustes de fábrica.
2. El equipo tiene una salida de audio. Si no la tiene, se puede trabajar igual, sin escuchar (excepción E1).
3. No hace falta conexión a internet ni cuenta de usuario.

### 3.2 Postcondiciones

1. El proyecto queda guardado en un archivo `.tunner` que se abre de nuevo exactamente igual.
2. Existen un máster WAV estéreo de 24 bits y 48 kHz, un WAV por pista, un MIDI y un MusicXML.
3. La suma de las pistas exportadas reconstruye el máster.
4. MIDI y MusicXML se abren en otros programas con las mismas pistas, nombres e instrumentos.

---

## 4. Diagrama de Secuencia

```mermaid
sequenceDiagram
    autonumber
    actor M as Músico
    participant E as Estudio de canción
    participant C as Modelo de canción
    participant A as Motor de audio
    participant F as Archivos

    M->>E: Elige «Nueva canción» y una plantilla
    E->>C: Crea proyecto, pistas y tempo
    C-->>E: Proyecto listo
    M->>E: Escribe notas en el piano roll
    E->>C: Añade notas a la pista
    C-->>E: Actualiza piano roll y partitura
    E->>A: Reproduce lo escrito
    A-->>M: Sonido con el instrumento de la pista
    M->>E: Ordena secciones y ajusta la mezcla
    E->>C: Guarda el cambio en el historial
    C->>F: Autoguardado
    M->>E: Exporta la canción
    E->>A: Procesa el mismo grafo que se escucha
    A->>F: Máster y pistas separadas
    C->>F: MIDI y MusicXML
    F-->>M: Carpeta con los archivos y botón para abrirla
```

---

## 5. Flujo Principal de Eventos

1. El músico abre Tunner y elige «Nueva canción». Selecciona la plantilla «Banda».
2. El estudio muestra cuatro pistas (batería, bajo, acordes y melodía), a 100 BPM en 4/4.
3. El músico cambia la tonalidad a La menor y crea las cinco secciones.
4. Escribe la batería en el piano roll y la repite en las secciones que quiere.
5. Escribe los acordes con sus cifrados. El estudio propone una disposición de notas, que puede aceptar o cambiar.
6. Escribe el bajo en el piano roll y la melodía en la partitura. Ambas vistas muestran siempre las mismas notas.
7. Reproduce, corrige y repite el tramo que está trabajando.
8. Cambia el instrumento de una pista mientras suena.
9. Ajusta volumen y panorama en el mezclador, y comprueba el nivel del máster.
10. Exporta. El estudio muestra dónde quedaron los archivos y permite abrir la carpeta.
11. Cierra y vuelve a abrir el proyecto. Todo está como lo dejó.

---

## 6. Flujos Alternativos y Excepciones

### Flujo alternativo A1: empezar por la partitura

- En el paso 4, el músico escribe en la partitura. El piano roll se actualiza a la vez.

### Flujo alternativo A2: arrepentirse de un cambio

- En cualquier paso, deshacer revierte la última acción de pistas, notas o mezcla, en el orden en que se hizo.

### Flujo alternativo A3: la IA hace el trabajo (fase 4)

- El músico pide la canción con sus palabras. La IA usa las herramientas del MCP y cada cambio aparece marcado en el estudio. Una sola acción de deshacer revierte la petición completa.

### Flujo de excepción E1: no hay salida de audio

- El estudio avisa y ofrece reintentar. Se puede escribir, mezclar, guardar y exportar sin escuchar.

### Flujo de excepción E2: la app se cierra a la fuerza

- Al abrirla, ofrece recuperar el proyecto. Se pierden como máximo los últimos 10 segundos.

### Flujo de excepción E3: no se puede escribir en la carpeta elegida

- La exportación no empieza. El estudio explica el motivo y permite elegir otra carpeta. El proyecto no se altera.

### Flujo de excepción E4: falta el sonido de un instrumento

- La pista se muestra marcada y usa un sustituto que se indica por su nombre. Nunca suena otro instrumento sin avisar.

---

## 7. Criterios de Calidad

| Criterio | Valor exigido | Cómo se mide |
|---|---|---|
| Fidelidad entre escuchar y exportar | Diferencia menor de −60 dBFS | Resta de la reproducción grabada y el archivo exportado |
| Sincronía del cabezal | 10 ms o menos | Marca visual frente a marca sonora en una grabación |
| Fluidez del piano roll | 60 imágenes por segundo con 5.000 notas | Medición de cuadros en el equipo de referencia |
| Cortes de audio | Ninguno en una reproducción completa | Contador del motor de audio |
| Conservación del proyecto | Idéntico tras guardar y abrir | Comparación del contenido |
| Facilidad de uso | Primera pista creada sin ayuda | Observación de una persona que no conoce Tunner |
| Idiomas | Mismo recorrido en español e inglés | Prueba en ambos idiomas |
