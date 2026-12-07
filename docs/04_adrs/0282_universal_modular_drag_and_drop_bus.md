# ADR 0282: Bus Modular Universal de Drag and Drop (lib/core/drag_drop/)

- **Estado:** Aceptado
- **Fecha:** 2026-12-07
- **Fase Asociada:** Fase 4 (Endurecimiento Arquitectonico e Hiperconectividad DAW)
- **Relacionado:** Issues `#527` y `#528`; Caso de Uso `UC-268`; ADR `0004` (Monolito Modular Feature-First), ADR `0281` (10 Estudios Simulables)
- **Autor:** Tunner Architecture Team

---

## Contexto

Tunner Studio integra 32 modulos *feature-first* (Consola DJ Dual-Deck, Motor de Partituras SMuFL, Boveda Multimedia, Rack Modular, 10 Estudios Simulables clase GarageBand, Grabador de Practica, Biblioteca de Canciones, Analizador de Acordes, Sintetizador SF2, Explorador de Archivos `.tun` e Importador Universal) sobre una arquitectura monolitica modular estricta gobernada por el grafo de importaciones aciclico (`ARCH-07`, validado por `import_graph_architecture_test.dart`) y la pureza absoluta de la capa de dominio (`ARCH-09`).

Hasta esta decision, la transferencia directa de activos musicales (stems WAV/FLAC, partituras MusicXML/MIDI/ABC, tomas de practica, parches SF2, acordes detectados, modulos de rack y archivos externos del sistema operativo) entre distintas vistas de la estacion de trabajo requeria integraciones punto a punto acopladas entre emisores (*sources*) y receptores (*targets*). En un entorno DAW con $N$ fuentes de arrastre y $M$ destinos potenciales, el acoplamiento directo presenta tres problemas estructurales severos:

1. **Explosion combinatoria $O(N \times M)$:** Cada nuevo modulo fuente requiere conocer los contratos de aceptacion y mutacion de cada destino existente, violando el principio de inversion de dependencias (DIP) e introduciendo riesgo de ciclos de dependencias fuertemente conexos (SCC) entre features.
2. **Inconsistencia ergonomica y temporal entre plataformas:** Los umbrales de activacion de gestos difieren entre escritorio (raton/trackpad con riesgo de arrastres accidentales por micro-movimientos) y tactil (conflictos entre scroll vertical, seleccion y arrastre). Asimismo, las transferencias entre pestanas del shell (`MainAppShell`) resultan impracticables sin navegacion asistida durante el arrastre (*spring-loaded tabs*).
3. **Ausencia de atomicidad, trazabilidad y accesibilidad:** Las operaciones de suelta (*drop*) que mutan multiples subsistemas (por ejemplo, cargar un stem en Deck A, insertar una pista en el Timeline o importar archivos del sistema operativo) carecen de un historial unificado de deshacer/rehacer y de un equivalente determinista por teclado para usuarios con necesidades de accesibilidad o flujos de trabajo sin raton.

---

## Decision

Se introduce el subsistema transversal **`lib/core/drag_drop/`**, un **Bus Modular Universal de Drag and Drop** desacoplado por contrato de dominio que reduce la complejidad de integracion de $N \times M$ a $N + M$ sin introducir dependencias entre features ni violar la pureza del dominio.

### 1. Componentes Nucleares del Subsistema (`lib/core/drag_drop/`)

1. **`StudioDragPayload` (Dominio Puro):**
   Entidad inmutable tipada que encapsula el activo transferido mediante un discriminador semantico de tipo (`audioStem`, `scoreAsset`, `midiClip`, `chordProgression`, `sf2Patch`, `rackModule`, `practiceTake`, `externalOsFiles`, `batchSelection`), identificador de origen, metadatos verificables, referencia al recurso y modificadores de intencion (`move`, `copy`, `link`, `replace`). Soporta seleccion multiple atomica (*batch payload*).
2. **`StudioDropCompatibilityRegistry` (Registro Declarativo):**
   Registro centralizado en el que cada modulo declara de forma declarativa sus capacidades de aceptacion (`targetId`, tipos de `StudioDragPayload` admitidos, predicado puro de validacion contextual, etiqueta de accion para feedback visual y prioridad de resolucion). Ninguna fuente conoce a ningun destino; la compatibilidad se resuelve en $O(1)$ amortizado por tabla indexada de tipos.
3. **`StudioDragDropRouter` (Enrutador de Ejecucion):**
   Orquesta el despacho de una suelta validada desde `StudioDropCompatibilityRegistry` hacia el manejador registrado del destino, resolviendo politicas de modificadores (`Alt` para duplicar/copiar, `Shift` para enlazado o insercion forzada, lote *batch* secuencial o atomico) y encapsulando el resultado en una respuesta tipada (`StudioDropResult`) con comando reversible opcional.
4. **`StudioDragSessionController` (Maquina de Estados Reactiva):**
   Controlador determinista que gobierna el ciclo de vida completo de una sesion de arrastre: `idle` -> `pendingGesture` -> `dragging` -> `hoveringCompatible` / `hoveringIncompatible` -> `committing` -> `completed` / `cancelled` / `failed`. Expone estado inmutable selectivo para evitar reconstrucciones masivas del arbol de widgets y coordina la vista previa contextual (cursor semantico, borde de destino y etiqueta de accion).
5. **`StudioDropUndoStack` (Pila de Reversion Atomica):**
   Historial acotado de transacciones `StudioDropCommand` (`execute` / `undo` / `redo`) que permite revertir operaciones de suelta completadas (incluyendo sueltas en lote y asignaciones entre vistas) con garantia de consistencia de estado y sin fugas de memoria.
6. **`IExternalOsFileDropPort` (Puerto de Infraestructura para Suelta Externa del SO):**
   Interfaz pura en la capa de dominio/core implementada por adaptadores de infraestructura especificos por plataforma (Linux/macOS/Windows) que traduce rutas arrastradas desde el gestor de archivos del sistema operativo en un `StudioDragPayload` validado (aplicando confinamiento de rutas, verificacion de extensiones permitidas y limites de tamano antes de entrar al bus).

### 2. Constantes Ergonomicas, Temporales y de Accesibilidad Documentadas

En estricto cumplimiento de `AGENTS.md` (Seccion 5.3, prohibicion de numeros magicos sin documentacion matematica/ergonomica), se establecen las siguientes constantes canonicas:

| Constante | Valor Canonico | Justificacion Ergonomica y Tecnica |
| :--- | :--- | :--- |
| **Spring-Loaded Tabs Delay** | `450 ms` | Tiempo de permanencia del puntero sobre una pestana de `MainAppShell` durante un arrastre activo antes de conmutar automaticamente de vista. Seleccionado en el punto optimo de la curva de Fitts y estandares de escritorio (rango 400-500 ms): suficientemente largo para evitar cambios involuntarios al cruzar la barra de pestanas en diagonal, y suficientemente breve para mantener la continuidad cognitiva del arrastre entre modulos. |
| **Touch Long-Press Delay** | `220 ms` | Umbral temporal para iniciar un arrastre en pantallas tactiles. Permite distinguir inequivoquamente entre un toque rapido (`< 150 ms`), un gesto de desplazamiento (*scroll* inmediato por velocidad) y una intencion deliberada de arrastre, reduciendo la latencia percibida respecto al estandar generico de 500 ms que resulta lento en flujos musicales interactivos. |
| **Mouse Drag Slop** | `6.0 px` | Desplazamiento euclidiano minimo en pixeles logicos ($\sqrt{\Delta x^2 + \Delta y^2} \ge 6.0\text{ px}$) tras `pointerDown` con raton o trackpad antes de transicionar de `pendingGesture` a `dragging`. Filtra temblores involuntarios al hacer clic sobre controles de alta densidad (faders, notas en pentagrama, perillas) sin introducir retardo perceptible en el inicio del arrastre. |
| **Atajo de Teclado de Transferencia** | `Ctrl+Shift+M` | Alternativa 100% accesible al arrastre con puntero: captura el elemento enfocado como `StudioDragPayload`, consulta `StudioDropCompatibilityRegistry` y abre un selector modal filtrable de destinos compatibles para ejecutar el mismo `StudioDragDropRouter` y registrar la operacion en `StudioDropUndoStack`. |

### 3. Reglas de Aislamiento Arquitectonico

- `lib/core/drag_drop/domain/` contiene exclusivamente Dart puro (cero imports de `package:flutter`, `dart:io` o `lib/features/*`).
- Los adaptadores concretos de cada feature registran sus *drop targets* y *drag sources* en el punto de composicion (`lib/app/` o fachada de feature), evitando cualquier ciclo SCC (`ARCH-07`).
- Todos los indicadores visuales (overlays de destino, resaltados de compatibilidad, badges de lote) consumen estrictamente `StudioThemeScope.tokensOf(context)` y `StudioIcon`, cumpliendo con el gate `US-9`.

---

## Consecuencias

### Positivas
- **Desacoplamiento $N \times M \to N + M$:** Agregar una nueva fuente (por ejemplo, un nuevo estudio simulable) o un nuevo destino (por ejemplo, un canal auxiliar del mezclador) requiere un unico registro en `StudioDropCompatibilityRegistry`, sin modificar ningun otro feature.
- **Preservacion del Grafo Aciclico (`ARCH-07`):** Cero dependencias cruzadas entre `lib/features/*`; el bus opera como infraestructura transversal limpia en `lib/core/drag_drop/`.
- **Paridad Multiplataforma y Accesibilidad Total:** Comportamiento determinista en Linux, macOS, Windows, Android e iOS, con soporte nativo para suelta externa del SO (`IExternalOsFileDropPort`) y flujo completo por teclado (`Ctrl+Shift+M`).
- **Seguridad Operativa:** Validacion previa de compatibilidad en tiempo real, modificadores semanticos (`Alt`/`Shift`), ejecucion atomica de lotes y reversion determinista mediante `StudioDropUndoStack`.
- **Testabilidad Headless en CI:** Toda la logica de compatibilidad, enrutamiento, maquina de estados, temporizadores de *spring-loaded tabs* y pila de deshacer es verificable mediante pruebas unitarias puras en Dart sin requerir motor grafico ni sistema de archivos real.

### Negativas y Trade-offs
- **Indireccion en el trazado de depuracion:** Al eliminar llamadas directas entre features, el seguimiento de una operacion de suelta requiere inspeccionar el registro de rutas en `StudioDropCompatibilityRegistry` y los eventos emitidos por `StudioDragSessionController`. Se mitiga mediante telemetria estructurada en `IStudioLogger` con `sessionId`, `sourceId`, `targetId` y `payloadType`.
- **Disciplina en el registro de comandos reversibles:** Cada destino que soporte mutaciones destructivas debe implementar su `StudioDropCommand` correspondiente para participar en `StudioDropUndoStack`; de lo contrario, el router marca la operacion como no reversible en el resultado.

---

## Alternativas Consideradas

### Alternativa 1: Integracion directa con `Draggable<T>` / `DragTarget<T>` de Flutter por feature
- **Descripcion:** Usar los widgets estandar de Flutter acoplando tipos concretos de dominio de cada feature en cada `DragTarget`.
- **Motivo de rechazo:** Provoca acoplamiento $N \times M$ directo entre features, dispara violaciones de `ARCH-07` (ciclos de importacion entre modulos), no resuelve el salto entre pestanas (*spring-loaded tabs*), no unifica la suelta externa desde el sistema operativo ni provee un flujo equivalente por teclado o una pila centralizada de deshacer.

### Alternativa 2: Bus de eventos generico basado en mapas no tipados (`Map<String, dynamic>`)
- **Descripcion:** Emitir eventos libres sobre el `SignalBus` existente de audio/control con payloads JSON sin tipado estatico.
- **Motivo de rechazo:** Pierde seguridad de tipos en tiempo de compilacion, dificulta la validacion previa en *hover* (necesaria para feedback visual inmediato de compatibilidad/incompatibilidad) y mezcla trafico de interaccion de UI con el bus de senales de control DSP de baja latencia.

### Alternativa 3: Comandos de portapapeles (`Copy/Paste`) exclusivamente, sin Drag and Drop universal
- **Descripcion:** Limitar la transferencia entre modulos a operaciones explicitas de copiar y pegar.
- **Motivo de rechazo:** Degrada severamente la ergonomia esperada en un DAW moderno (manipulacion directa de stems, clips, acordes y archivos del SO) y rompe la continuidad visual en flujos de produccion y ensayo en vivo.

---

## Verificacion y Criterios de Aceptacion

1. `import_graph_architecture_test.dart` reporta 0 ciclos SCC y 0 violaciones de pureza de dominio en `lib/core/drag_drop/domain/`.
2. `us_9_tokens_migration_test.dart` reporta 0 violaciones de colores o iconos hardcodeados en la capa de presentacion del bus.
3. Cobertura unitaria $\ge 90\%$ sobre `StudioDragPayload`, `StudioDropCompatibilityRegistry`, `StudioDragDropRouter`, `StudioDragSessionController`, `StudioDropUndoStack` y contratos de `IExternalOsFileDropPort`.
4. Validacion determinista de los umbrales temporales y geometricos (`450 ms`, `220 ms`, `6.0 px`) y del flujo accesible `Ctrl+Shift+M` en pruebas automatizadas de widget.
