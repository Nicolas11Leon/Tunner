# Guía de Contribución para Tunner (Contributing Guide)

¡Bienvenido a la comunidad de **Tunner**!

Tunner es una estación de trabajo acústica, de síntesis procedural, notación musical y pedagogía de código abierto diseñada para transformar y democratizar la educación y la producción musical con precisión de conservatorio.

Tanto si eres **músico, educador, ingeniero de DSP, desarrollador Flutter, especialista en C++/Rust o diseñador de experiencias**, tu perspectiva y talento son fundamentales para construir el software musical libre más avanzado y riguroso del mundo.

---

## 1. Filosofía y Principios Innegociables

Antes de escribir tu primera línea de código, te pedimos familiarizarte con nuestra constitución técnica descrita en [AGENTS.md](AGENTS.md). En Tunner nos regimos por principios de ingeniería estrictos:

1. **100% Offline-First:**  
   Todo el procesamiento de señales, síntesis, afinación, edición de partituras y analítica pedagógica debe ejecutarse **localmente en el dispositivo del usuario**. Prohibida cualquier dependencia de red, telemetría o servicios en la nube.
2. **Clean Architecture Disciplinada:**  
   * **Capa de Dominio (`lib/*/domain/`):** Dart puro. Cero dependencias de Flutter, widgets, paquetes externos de UI o plugins de plataforma. Alberga entidades matemáticas, modelos musicales y algoritmos puros.
   * **Capa de Datos e Infraestructura (`lib/*/data/`):** Implementaciones concretas, decodificación de archivos binarios (SF2, MIDI, MusicXML), persistencia atómica y streams de micrófono.
   * **Capa de Presentación (`lib/*/presentation/`):** Widgets reactivos de Flutter, ViewModels, CustomPainters y layouts adaptativos. La UI jamás accede al hardware ni a los códecs directamente.
3. **Disciplina de Audio, Puertos y Hardware:**  
   * **Cero bucles de espera activa (*Zero Busy-Waiting*):** Ningún hilo o Isolate puede monopolizar la CPU en bucles vacíos. Debe cederse el tiempo al sistema operativo.
   * **Latencia Sub-10ms:** Las cadenas de DSP y relojes de transporte deben minimizar el tamaño de buffers para una respuesta instantánea entre el oído y la pantalla.
   * **Bypass de DSP Telefónico:** La captura de audio debe solicitarse en modo crudo (`AudioSource.UNPROCESSED`) para evitar que la cancelación de eco y compresión del OS degraden los armónicos instrumentales.
   * **Seguridad Acústica Anti-Feedback:** El monitoreo en vivo solo se autoriza mediante `PortPermissionBroker` si se detectan auriculares o interfaces externas conectadas, previniendo acoples por altavoces.
4. **Política de Tono Técnico Riguroso (Zero Emojis Policy):**  
   * La documentación técnica de Tunner se rige por estándares de conservatorio y rigor científico.
   * Queda estrictamente prohibido el uso de emojis o lenguaje informal en el código fuente, commits, tests y documentos en `docs/`.
5. **Calidad y Verificación Rigurosa:**  
   * Todo nuevo desarrollo debe acompañarse de pruebas unitarias o de integración.
   * La suite de pruebas debe pasar al 100% (`flutter test`).
   * Cero errores y cero advertencias en el análisis estático (`flutter analyze`).
6. **Código conectado:** todo archivo nuevo de `lib/` debe usarse desde la app o desde el MCP. Una prueba (`test/core/architecture/unused_code/unused_code_test.dart`) lo comprueba; los casos anteriores están en la lista de excepciones `test/core/architecture/unused_code/unused_code_list.txt`, que solo puede reducirse.

---

## 2. Protocolo Obligatorio de Documentación Previa y Decisiones (ADRs)

En Tunner no se escribe una sola línea de código sin haber completado previamente la cadena documental canónica. Consulta el manual completo en [docs/00_standards/standard_engineering_and_documentation_protocol.md](docs/00_standards/standard_engineering_and_documentation_protocol.md).

Para cualquier contribución que añada funcionalidad o altere la arquitectura, es **estrictamente obligatorio** redactar y vincular:

1. **Documento Técnico de Arquitectura (`docs/01_product_vision/`):**  
   Utilizando la [Plantilla de Documentación](docs/templates/plantilla_documentacion.md). Debe incluir formulación matemática en LaTeX (KaTeX), fundamentos acústicos y requerimientos atómicos verificables.
2. **Caso de Uso Canónico (`docs/02_use_cases/`):**  
   Clasificado secuencialmente (`00` a `N`) utilizando la [Plantilla de Caso de Uso](docs/templates/plantilla_caso_de_uso.md). Debe contener obligatoriamente:
   * Diagrama formal de Casos de Uso en Mermaid (`flowchart LR`).
   * Diagrama de Secuencia en Mermaid (`sequenceDiagram`).
   * Precondiciones, postcondiciones, flujo principal, alternativos y de error.
3. **Registro de Decisión de Arquitectura / ADR (`docs/04_adrs/`):**  
   Numerado secuencialmente (`0001` a `NNNN`). Cualquier encrucijada técnica, selección de códec, modelo de datos, gestión de puertos o política de seguridad debe quedar registrada para la posteridad con su Estado, Contexto, Decisión y Consecuencias.
4. **Plan de Implementación Formal (`docs/05_implementation_plans/`):**  
   Utilizando la [Plantilla de Plan de Implementación](docs/templates/plantilla_plan_implementacion.md). Delimita el alcance (In-Scope vs Out-of-Scope) y define la hoja de ruta paso a paso (Dominio -> Infraestructura -> Presentación -> Pruebas).

---

## 3. ¿Cómo Puedes Colaborar?

Buscamos diversos perfiles interdisciplinarios:

### 3.1 Músicos, Compositores y Docentes
* Proponer o calibrar nuevos **temperamentos históricos** y sistemas de afinación microtonal (Maqamat, Slendro/Pelog, sistemas de entonación justa).
* Crear partituras y ejercicios pedagógicos de dominio público para el catálogo de estudio.
* Validar la respuesta tímbrica y afinación en instrumentos orquestales, folclóricos y étnicos reales.
* Proponer nuevas metodologías de entrenamiento auditivo y evaluación de ritmo.

### 3.2 Ingenieros de Audio y DSP
* Proponer y refinar algoritmos de detección de tono (variantes avanzadas de YIN, SWIPE, MPM polifónico).
* Desarrollar y optimizar filtros acústicos digitales (filtros comb, notch adaptativos para micrófonos, filtros IIR/FIR).
* Expandir el motor de síntesis de tablas de ondas (SoundFont SF2/SFZ) y modelado físico de instrumentos.

### 3.3 Desarrolladores Flutter y Dart
* Optimizar los `CustomPainter` de la notación musical SMuFL para mantener 60/120 FPS sin caídas de cuadros.
* Mejorar la accesibilidad, lectores de pantalla y navegación por teclado en escritorio.
* Implementar nuevos componentes modulares para el Rack de Estudio y la Consola Multitarea.
* Añadir soporte para nuevas plataformas o empaquetado nativo (Flatpak, AppImage, APK, macOS DMG).

### 3.4 Ingenieros de Sistemas (C++, Rust y `dart:ffi`)
* Ayudar en el diseño del futuro motor DSP nativo compilado mediante `dart:ffi` para procesamiento por bloques de ultra baja latencia ($\le 3\text{ ms}$).
* Optimizaciones SIMD para cálculo vectorial en transformadas de Fourier y autocorrelación.

### 3.5 Diseñadores, Traductores y Documentadores
* Internacionalización (i18n): Traducir la interfaz a más idiomas (inglés, francés, alemán, japonés, portugués, etc.).
* Redactar guías de estudio acústico, manuales interactivos y tutoriales para usuarios noveles.

---

## 4. Entorno de Desarrollo y Puesta en Marcha

### Requisitos
* [Flutter SDK](https://flutter.dev/docs/get-started/install) (Canal estable `3.41+` / Dart `^3.11.5`).
* [Dart SDK](https://dart.dev/get-dart) incluido con Flutter.
* Git.

### Configuración Inicial
```bash
# 1. Haz un fork del repositorio en GitHub y clónalo localmente
git clone https://github.com/TU_USUARIO/Tunner.git
cd Tunner

# 2. Configura el repositorio original como upstream
git remote add upstream https://github.com/Nicolas11Leon/Tunner.git
git fetch upstream

# 3. Descarga las dependencias del proyecto
flutter pub get

# 4. Verifica el estado del código con el linter oficial
flutter analyze --no-fatal-infos

# 5. Ejecuta la suite de pruebas automatizadas
flutter test
```

---

## 5. Flujo Canónico de Trabajo (GitFlow & Pull Requests a `qa`)

### 5.1 Regla Innegociable: Solo el Mantenedor Principal toca `main`

> [!IMPORTANT]
> **La rama `main` está estrictamente protegida.**  
> Únicamente el Mantenedor Principal ([@Nicolas11Leon](https://github.com/Nicolas11Leon)) tiene permisos para fusionar en `main` al consolidar una versión canónica de release.  
> **Toda contribución comunitaria debe ramificarse desde `qa` y enviarse mediante Pull Request con destino a `qa`.**

```mermaid
gitGraph
    commit id: "v1.0.0 (main)"
    branch qa
    checkout qa
    commit id: "qa-base"
    branch feature/tarea-comunitaria
    checkout feature/tarea-comunitaria
    commit id: "feat: clean architecture"
    commit id: "test: unit & regression"
    checkout qa
    merge feature/tarea-comunitaria id: "PR merge a qa"
    checkout main
    merge qa id: "Release Oficial (Solo Mantenedor)"
```

### 5.2 Protocolo de Contribución Paso a Paso

1. **Reclama la Tarea en GitHub Issues / Projects:**  
   Antes de escribir código, busca una tarea en el [Tablero Kanban de GitHub Projects](https://github.com/Nicolas11Leon/Tunner/projects) o en los [Issues abiertos](https://github.com/Nicolas11Leon/Tunner/issues). Deja un comentario: *"Deseo trabajar en este issue"*. Un mantenedor te lo asignará oficialmente para evitar esfuerzos duplicados.
2. **Crea una rama a partir de `qa`:**
   ```bash
   git fetch upstream
   git checkout -b feature/nombre-descriptivo upstream/qa
   # o para corrección de errores:
   git checkout -b fix/descripcion-del-bug upstream/qa
   ```
3. **Desarrolla siguiendo Clean Architecture:**
   * Las reglas de negocio van en `lib/features/<modulo>/domain/` (Dart puro, sin dependencias de Flutter UI ni paquetes de terceros).
   * Los accesos a hardware, streams y códecs van en `lib/features/<modulo>/data/` o `lib/core/audio/infrastructure/`.
   * Los widgets y controladores van en `lib/features/<modulo>/presentation/`.
4. **Escribe pruebas unitarias y de integración:**
   * Cada nueva entidad o caso de uso de dominio debe tener su archivo de test en `test/features/<modulo>/` o `test/core/`.
5. **Verifica antes de hacer commit:**
   ```bash
   flutter analyze --no-fatal-infos   # Debe reportar 0 issues
   flutter test                      # 100% de las pruebas deben pasar
   ```
6. **Realiza commits atómicos siguiendo Conventional Commits (Política de Cero Emojis):**
   * `feat: add Kirnberger II temperament calculation`
   * `fix: prevent divide by zero in centroid calculation for silent audio`
   * `docs: clarify buffer size impact on MPM algorithm`
   * `test: add unit tests for SoundFont sample looping`
7. **Envía tu Pull Request contra `qa`:**
   * Abre el PR en GitHub seleccionando **`base: qa`** (nunca `base: main`).
   * Describe de manera concisa el problema que resuelve y las decisiones técnicas tomadas.
   * Vincula el issue correspondiente (ej. `Closes #XX`).

---

## 6. Tablero Kanban de GitHub Projects e Ideas para Empezar

Todas las tareas de Tunner se visualizan y organizan en el **Tablero Kanban Oficial de GitHub Projects**:
* **Enlace al Tablero:** [Tunner Kanban Board](https://github.com/Nicolas11Leon/Tunner/projects)

### Áreas de Colaboración Inmediata ("Good First Issues" y "Help Wanted")

* [ ] **Scripts y Plantillas para Tunner DSL (`.tun`):** Crear nuevas plantillas de composición declarativa en `assets/dsl/` para cadenas de masterización, sintetizadores o jam sessions.
* [ ] **Añadir nuevos temperamentos históricos:** Implementar nuevos sistemas (ej. Werckmeister IV, Kirnberger I o temperamento Neidhardt) en `lib/features/tuner/domain/temperaments.dart`.
* [ ] **Ampliación de presets de instrumentos:** Añadir más instrumentos étnicos y tradicionales en `UniversalInstrumentCatalog` respetando la taxonomía Hornbostel-Sachs.
* [ ] **Mejoras de accesibilidad visual:** Agregar temas de alto contraste y compatibilidad con modos monocromáticos para daltonismo en `TunnerThemePalette`.
* [ ] **Internacionalización (i18n):** Modularizar las cadenas de texto de las pantallas en archivos `arb` para soporte multilingüe.
* [ ] **Benchmarks de rendimiento:** Escribir benchmarks en Dart para medir los nanosegundos por muestra consumidos por los algoritmos MPM y NSDF.

---

## 7. Código de Conducta y Respeto Mutuo

En el proyecto Tunner creemos en una colaboración basada en:
* **Rigor científico y honestidad intelectual.**
* **Respeto, empatía e inclusión** hacia personas de todos los niveles de experiencia, orígenes y disciplinas (tanto músicos sin formación en código como programadores sin formación musical).
* **Crítica constructiva centrada en el código y la arquitectura**, nunca en las personas.

---

## 8. Contacto y Comunicación

Para preguntas técnicas, propuestas de diseño o dudas sobre la arquitectura:
* **Creador y Arquitecto Principal:** Nicolás León ([@Nicolas11Leon](https://github.com/Nicolas11Leon)).
* **Issues de GitHub:** Utiliza los templates de Issues en el repositorio para reportar bugs o debatir nuevas funcionalidades.

¡Gracias por ser parte del futuro del software musical libre!
