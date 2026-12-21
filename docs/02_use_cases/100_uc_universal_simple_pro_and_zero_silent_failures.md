# Use Case Specification: Universal Simple | Pro Mode & Zero-Silent-Failure Studio Workflows

---

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-100-SIMPLE-PRO-STUDIO-UX`
- **Nombre Canónico:** `Operar herramientas de Tunner con divulgación progresiva (Simple | Pro) y confirmación explícita de estado y archivos`
- **Fase Asociada:** `Fase 4`
- **Actor Principal:** `Músico / Estudiante / Productor`
- **Actores Secundarios:** `Hardware de Audio (Micrófono/Altavoces)`, `Sistema de Archivos Local`, `Canvas UI (60/120 FPS)`
- **Estado:** `Approved`

---

## 1. Descripción Breve y Propósito

Garantizar que cualquier usuario pueda utilizar de inmediato las herramientas principales de Tunner (Afinador, Grabadora de Práctica, AutoTune Vocal, Metrónomo, Partituras, Mezclador, Consola DJ, Bóveda Multimedia y Pedagogía) mediante una interfaz **Simple** intuitiva, sin jerga técnica invasiva y con confirmación explícita de cada grabación/exportación, manteniendo acceso completo en 1 clic a todos los controles de ingeniería mediante **Modo Pro / Ajustes Avanzados**.

---

## 2. Diagrama de Caso de Uso (Mermaid)

```mermaid
flowchart LR
    User(("Músico / Estudiante"))
    subgraph TunnerSystem ["Sistema Tunner (Monolito Local Offline-First)"]
        UC1(["UC-100: Alternar Modo Simple y Pro"])
        UC2(["Grabar Toma con Confirmación y Carpeta"])
        UC3(["Afinar Voz / Toma en 1 Clic (AutoTune)"])
        UC4(["Configurar Hardware con VU y Tono de Prueba"])
        UC5(["Expandir Ajustes Avanzados por Módulo"])
    end
    User --> UC1
    User --> UC2
    User --> UC3
    User --> UC4
    UC1 --> UC5
```

---

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones
1. La aplicación Tunner se ejecuta de forma 100% local sin requerir conexión a Internet.
2. El motor de audio nativo (`miniaudio`) y la capa de almacenamiento local (`IPlatformFileGateway`) están disponibles o degradan con mensaje explícito.

### 3.2 Postcondiciones
1. La preferencia global `Simple | Pro` y el estado de `Ajustes avanzados` por módulo quedan persistidos en `AppUserSettingsEntity`.
2. Toda grabación o exportación exitosa muestra nombre de archivo, ruta real en disco y botón `Abrir carpeta`; todo error muestra causa y acción de recuperación.
3. Los medidores (VU, compresor, playhead, afinación) operan de forma reactiva a 60/120 FPS sin bloquear el hilo de interfaz.

---

## 4. Diagrama de Flujo y Secuencia (Mermaid)

```mermaid
sequenceDiagram
    autonumber
    actor U as Usuario
    participant UI as Presentation Layer (Simple | Pro)
    participant VM as Feature Controller / ViewModel
    participant IO as Audio Engine & File Gateway (Data)
    participant Domain as Pure Dart Domain

    U->>UI: Inicia acción (Grabar / Afinar Toma / Exportar)
    UI->>VM: Despacha comando con parámetros Simple o Avanzados
    VM->>Domain: Valida configuración y nombre de archivo
    VM->>IO: Ejecuta captura/procesamiento en Isolate o motor nativo
    alt Éxito
        IO-->>VM: Retorna ruta absoluta real y metadatos
        VM-->>UI: Actualiza streams reactivos y estado de confirmación
        UI-->>U: Muestra confirmación con ruta real + [Escuchar] + [Abrir carpeta]
    else Error de hardware, permiso o disco
        IO-->>VM: Propaga excepción tipada
        VM-->>UI: Publica error estructurado sin descartarlo
        UI-->>U: Muestra banner claro de error + botón de reintento o solución
    end
```

---

## 5. Flujo Principal de Eventos (Happy Path)

1. **Paso 1:** El usuario abre Tunner y aterriza en **Modo Simple** (`AppDisplayMode.essential`) con navegación clara y controles esenciales.
2. **Paso 2:** El usuario ejecuta una acción clave (por ejemplo, pulsa **Grabar** y luego **Detener**, o selecciona un preset **Pop** en **AutoTune → Afinar Toma**).
3. **Paso 3:** El sistema procesa el audio fuera del hilo UI y persiste el resultado en una carpeta predecible (`Documentos/Tunner/Grabaciones/` o `exports/`).
4. **Paso 4:** La UI confirma inmediatamente el resultado con nombre de archivo, duración, ruta real y acciones directas (`Escuchar`, `Abrir carpeta`, `Renombrar`).
5. **Paso 5 (Opcional):** Si el usuario necesita control fino (Retune ms, formantes, temperamentos históricos, patchbay, voices/staves, MIDI Learn), expande **Ajustes avanzados** o cambia a **Modo Pro** sin perder su estado actual.

---

## 6. Flujos Alternativos y Excepciones

### Flujo Alternativo A1: Cambio dinámico Simple ↔ Pro
- El usuario alterna el selector global `Simple | Pro`; la vista actual preserva su obra, transporte y configuración activa revelando u ocultando los paneles avanzados de forma fluida.

### Flujo de Excepción E1: Permiso de micrófono denegado o grabación < 0.5 s
- El sistema nunca falla en silencio: muestra un banner accionable explicando el motivo (`Permiso de micrófono requerido` o `Grabación demasiado corta (< 0.5 s)`) y limpia cualquier archivo temporal incompleto.

### Flujo de Excepción E2: Error de lectura/escritura o formato incompatible
- El sistema preserva intacto el archivo/estado anterior y presenta un mensaje claro en español con opción de reintento.

---

## 7. Criterios de Calidad y No Negociables Asociados

- **Latencia:** $\le 10\text{ ms}$ entre señal/evento y actualización de medidores reactivos.
- **Consumo de CPU:** Cero bucles *busy-waiting*; síntesis y procesamiento WAV fuera del hilo principal.
- **Legibilidad y Accesibilidad:** Tamaño mínimo de fuente $\ge 10\text{ px}$, contraste WCAG AA en temas claros y oscuros, áreas táctiles $\ge 36\text{–}40\text{ px}$.
