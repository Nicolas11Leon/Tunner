# Backlog Maestro Auditado y Priorizado de Tunner (205 Issues)

- **Estado:** Auditado y sincronizado con GitHub
- **Total de Épicas:** 10
- **Total de User Stories / Issues:** 205
- **Ordenamiento:** Épica -> Prioridad (`P0` a `P3`) -> US -> Agente Experto -> Importancia -> Dificultad (SP Fibonacci)

## Resumen Ejecutivo por Épica

| Épica | Milestone | Agente Experto Principal | Issues | P0 | P1 | P2 | P3 | Story Points |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| `ARCH` | E01 - Arquitectura Limpia, Desacoplamiento y Cero Ciclos SCC | `agent:clean-architect` | 21 | 4 | 6 | 9 | 2 | 85 |
| `DSP` | E02 - Motor de Audio C11, DSP en Tiempo Real y FFI | `agent:c11-dsp-engineer` | 21 | 2 | 8 | 9 | 2 | 117 |
| `DJ` | E03 - Consola DJ Pro, Stems, Beatgrid y Hardware | `agent:dj-audio-specialist` | 21 | 0 | 9 | 10 | 2 | 92 |
| `TUNER` | E04 - Afinador Acústico, Detección Polifónica y Temperamentos | `agent:acoustics-pitch-scientist` | 21 | 0 | 7 | 10 | 4 | 78 |
| `NOTATION` | E05 - Partituras SMuFL, MusicXML, OMR y Editor | `agent:smufl-notation-architect` | 20 | 0 | 6 | 11 | 3 | 86 |
| `MODULAR` | E06 - Rack Modular, Síntesis Polifónica y Patchbay | `agent:modular-synth-engineer` | 20 | 0 | 4 | 9 | 7 | 89 |
| `VAULT` | E07 - Bóveda de Medios, Grabador Multipista y Almacenamiento | `agent:media-storage-engineer` | 20 | 0 | 8 | 9 | 3 | 75 |
| `PEDAGOGY` | E08 - Suite Pedagógica, Estudios Simulables y Ear Training | `agent:pedagogy-musicologist` | 20 | 0 | 5 | 10 | 5 | 74 |
| `UX` | E09 - UX/UI, Accesibilidad, Atajos y Fluidez 120 FPS | `agent:flutter-ux-120fps` | 20 | 0 | 5 | 12 | 3 | 81 |
| `QA` | E10 - QA Automatizado, CI/CD, MCP y Documentación | `agent:qa-ci-security-lead` | 21 | 0 | 10 | 6 | 5 | 85 |
| **TOTAL** | **10 Épicas** | **10 Agentes Especialistas** | **205** | **6** | **68** | **95** | **36** | **862** |

---
## E01 - Arquitectura Limpia, Desacoplamiento y Cero Ciclos SCC
- **Agente Experto:** `agent:clean-architect` | **Etiqueta:** `architecture`

| ID | Prioridad | Agente Experto | Importancia | Dificultad (SP) | Título y Descripción |
| :--- | :---: | :--- | :---: | :---: | :--- |
| `ARCH-01` | `P0-critical` | `agent:clean-architect` | Crítica (5/5) | **5** | **Extraer interfaz INativeAudioEnginePort en core/audio/domain para eliminar import de features/audio_synthesizer en StudioAudioDeviceMatrixService** — Resuelve violación coreIsolation y ciclo SCC(34) en studio_audio_device_matrix_service.dart:4-5. |
| `ARCH-03` | `P0-critical` | `agent:clean-architect` | Crítica (5/5) | **5** | **Romper ciclo Tarjan SCC(34) entre core/audio, core/channels y features/audio_synthesizer** — Elimina imports de data/ e infrastructure/ en core/channels/domain/studio_patchbay_routing_service.dart:3,5 dejando import_graph_architecture_test.dart 100% en verde. |
| `ARCH-04` | `P0-critical` | `agent:clean-architect` | Crítica (5/5) | **5** | **Desacoplar core/channels/domain/studio_patchbay_routing_service.dart de infrastructure y data** — Extraer puerto puro IPatchbayAudioSink en core/channels/domain/ para eliminar violaciones domainPurity (ARCH-09). |
| `ARCH-02` | `P0-critical` | `agent:clean-architect` | Crítica (5/5) | **3** | **Eliminar import directo de features/ en core/audio/infrastructure/studio_master_clock_service.dart** — Resuelve violación coreIsolation en studio_master_clock_service.dart:2 mediante interfaz INativeSequencerPort en core/audio/domain/. |
| `ARCH-06` | `P1-high` | `agent:clean-architect` | Alta (4/5) | **8** | **Atomizar vector_omr_engine.dart (actual 2,862 LOC) en pipeline modular <= 700 LOC por archivo** — Separar detección de pentagramas, reconocimiento de glifos y reconstrucción rítmica en módulos puros. |
| `ARCH-05` | `P1-high` | `agent:clean-architect` | Alta (4/5) | **5** | **Atomizar studio_audio_device_matrix_service.dart por debajo de 700 LOC (actual 776 LOC)** — Extraer control de presets/calibración y sincronización FFI a colaboradores enfocados respetando ARCH-10. |
| `ARCH-07` | `P1-high` | `agent:clean-architect` | Alta (4/5) | **5** | **Completar eliminación de Service Locator y singletons implícitos en lib/app/** — Garantizar inyección explícita desde StudioCompositionRoot en todos los servicios restantes. |
| `ARCH-08` | `P1-high` | `agent:clean-architect` | Alta (4/5) | **5** | **Desacoplar imports de infrastructure/ en capa presentation/ restantes en allowlist ARCH-04** — Reducir a cero las excepciones de presentationBoundary en import_graph_architecture_test.dart. |
| `ARCH-14` | `P1-high` | `agent:clean-architect` | Alta (4/5) | **3** | **Eliminar dynamic calls y casts inseguros en deserializadores JSON de settings** — Endurecer fromJson en AppUserSettingsEntity y AudioDeviceMatrixEntity ante archivos corruptos. |
| `ARCH-19` | `P1-high` | `agent:clean-architect` | Alta (4/5) | **3** | **Actualizar allowlist de import_graph_architecture_test.dart a 0 deuda nueva** — Bloquear regresiones de arquitectura en CI con política de trinquete estricto. |
| `ARCH-10` | `P2-medium` | `agent:clean-architect` | Media (3/5) | **5** | **Aislar adaptadores de Terminal OS para evitar dependencias cruzadas entre features** — Mover adaptadores concretos a lib/app/ manteniendo core/terminal 100% desacoplado. |
| `ARCH-15` | `P2-medium` | `agent:clean-architect` | Media (3/5) | **5** | **Modularizar StudioCompositionRoot en sub-ensambladores por dominio** — Dividir la composición en AudioRoot, DjRoot, PedagogyRoot y NotationRoot <= 400 LOC cada uno. |
| `ARCH-16` | `P2-medium` | `agent:clean-architect` | Media (3/5) | **5** | **Aislar dependencias de dart:io detrás de IPlatformFileGateway en features/** — Preparar portabilidad total y facilitar pruebas en memoria sin tocar disco real. |
| `ARCH-17` | `P2-medium` | `agent:clean-architect` | Media (3/5) | **5** | **Estandarizar manejo de errores tipados (Result/Failure) en servicios de infraestructura** — Eliminar bloques catch (_) silenciosos en audio, persistencia e importación. |
| `ARCH-09` | `P2-medium` | `agent:clean-architect` | Media (3/5) | **3** | **Estandarizar contratos de repositorio en lib/core/file_system/domain/** — Unificar firmas asíncronas y manejo de rutas relativas vs absolutas en IStudioFileSystemRepository. |
| `ARCH-11` | `P2-medium` | `agent:clean-architect` | Media (3/5) | **3** | **Unificar StudioPureNotifierMixin y eliminar dependencias Flutter en ViewModels de dominio** — Permitir pruebas headless puras en Dart VM sin importar package:flutter. |
| `ARCH-12` | `P2-medium` | `agent:clean-architect` | Media (3/5) | **3** | **Crear puertos puros para ISystemExplorerLauncher e IFilePickerPort** — Facilitar mocking determinista y pruebas multiplataforma sin canales nativos. |
| `ARCH-13` | `P2-medium` | `agent:clean-architect` | Media (3/5) | **3** | **Validar inmutabilidad total en entidades de core/music_domain/** — Asegurar listas inmodificables, const constructors y copyWith seguros en SongPackage y HierarchicalScore. |
| `ARCH-21` | `P2-medium` | `agent:clean-architect` | Media (3/5) | **2** | **Agregar verificación automática de límites de LOC (<= 700) en pre-commit/CI** — Automatizar la validación ARCH-10 sobre todos los archivos modificados en cada PR. |
| `ARCH-18` | `P3-low` | `agent:clean-architect` | Baja (2/5) | **2** | **Eliminar código muerto y métodos privados sin uso detectados por dart analyze** — Mantener el árbol lib/ limpio y sin símbolos huérfanos. |
| `ARCH-20` | `P3-low` | `agent:clean-architect` | Baja (2/5) | **2** | **Documentar mapa de dependencias de módulos en docs/01_architecture/** — Generar diagrama Mermaid actualizado de capas core/, features/, app/ y mcp/. |

---
## E02 - Motor de Audio C11, DSP en Tiempo Real y FFI
- **Agente Experto:** `agent:c11-dsp-engineer` | **Etiqueta:** `dsp-engine`

| ID | Prioridad | Agente Experto | Importancia | Dificultad (SP) | Título y Descripción |
| :--- | :---: | :--- | :---: | :---: | :--- |
| `DSP-18` | `P0-critical` | `agent:c11-dsp-engineer` | Crítica (5/5) | **5** | **Verificar alineación de memoria y cero allocations en callback de audio C11** — Auditar tunner_audio_engine.c para garantizar real-time safety (cero malloc/free/locks). |
| `DSP-04` | `P0-critical` | `agent:c11-dsp-engineer` | Crítica (5/5) | **3** | **Agregar crossfade sin clics (de-zippering) en todos los cambios de ganancia y mute C11** — Eliminar pops y clics audibles al activar mute, cue, crossfader o cambiar volumen. |
| `DSP-13` | `P1-high` | `agent:c11-dsp-engineer` | Alta (4/5) | **13** | **Soportar lectura streaming desde disco en C11 para archivos WAV/FLAC > 50 MB sin cargar todo en RAM** — Reducir drásticamente la huella de memoria al cargar pistas largas en DJ o Bóveda. |
| `DSP-01` | `P1-high` | `agent:c11-dsp-engineer` | Alta (4/5) | **8** | **Implementar resampler sinc polifásico SIMD en tunner_audio_engine.c para cambios de sample rate** — Mejorar fidelidad al reproducir archivos 44.1 kHz en motor 48/96 kHz sin aliasing. |
| `DSP-07` | `P1-high` | `agent:c11-dsp-engineer` | Alta (4/5) | **8** | **Optimizar WSOLA time-stretching en tunner_dj_fx.c para reducir artefactos en > ±15%** — Mejorar calidad de Key Lock y cambios extremos de BPM en Consola DJ. |
| `DSP-11` | `P1-high` | `agent:c11-dsp-engineer` | Alta (4/5) | **8** | **Implementar soporte de entrada de micrófono dúplex de baja latencia directamente en C11** — Unificar captura y reproducción en el mismo callback miniaudio para latencia < 10 ms. |
| `DSP-02` | `P1-high` | `agent:c11-dsp-engineer` | Alta (4/5) | **5** | **Implementar procesador de reverb Schroeder/Freeverb nativo en C11 para bus maestro** — Conectar el bus de reverb en tiempo real directamente dentro del callback de audio C11. |
| `DSP-05` | `P1-high` | `agent:c11-dsp-engineer` | Alta (4/5) | **5** | **Implementar analizador de espectro FFT en tiempo real en C11 con lectura lock-free desde Dart** — Acelerar visualizadores espectrales sin sobrecargar el isolate de UI. |
| `DSP-09` | `P1-high` | `agent:c11-dsp-engineer` | Alta (4/5) | **3** | **Agregar detección automática de xruns/buffer underruns en callback de miniaudio** — Exponer contador atómico de xruns para diagnóstico de rendimiento en vivo. |
| `DSP-14` | `P1-high` | `agent:c11-dsp-engineer` | Alta (4/5) | **2** | **Eliminar warnings de compilación clang/gcc en native/engine/*.c bajo -Wall -Wextra** — Asegurar compilación C11 limpia en Linux, macOS, Windows y Android NDK. |
| `DSP-03` | `P2-medium` | `agent:c11-dsp-engineer` | Media (3/5) | **8** | **Implementar panner binaural HRTF ligero en C11 para modo práctica con auriculares** — Integrar espacialización 3D en tiempo real para el preset Headphone Binaural Practice. |
| `DSP-12` | `P2-medium` | `agent:c11-dsp-engineer` | Media (3/5) | **8** | **Agregar cancelación adaptativa de eco acústico (AEC) en bucle de práctica** — Evitar que el metrónomo o backing track contamine la detección de tono del afinador. |
| `DSP-15` | `P2-medium` | `agent:c11-dsp-engineer` | Media (3/5) | **8** | **Implementar pool de voces polifónicas lock-free en C11 para síntesis MIDI/SF2** — Evitar recortes de notas en acordes densos y pasajes rápidos de piano/orquesta. |
| `DSP-06` | `P2-medium` | `agent:c11-dsp-engineer` | Media (3/5) | **5** | **Añadir soporte de sidechain ducking entre pistas en el grafo C11** — Permitir atenuación dinámica automática (ej. voz/mic sobre backing track). |
| `DSP-08` | `P2-medium` | `agent:c11-dsp-engineer` | Media (3/5) | **5** | **Implementar limitador look-ahead multibanda opcional en el bus maestro C11** — Añadir protección transparente de grado mastering sin bombeo. |
| `DSP-16` | `P2-medium` | `agent:c11-dsp-engineer` | Media (3/5) | **5** | **Soportar cambio de dispositivo de entrada de audio en caliente desde miniaudio FFI** — Permitir cambiar micrófono o interfaz USB sin reiniciar la aplicación. |
| `DSP-17` | `P2-medium` | `agent:c11-dsp-engineer` | Media (3/5) | **5** | **Añadir soporte de exportación offline rápida (bounce) directamente desde el grafo C11** — Renderizar mezclas y stems más rápido que tiempo real con exactamente los mismos FX. |
| `DSP-10` | `P2-medium` | `agent:c11-dsp-engineer` | Media (3/5) | **3** | **Exponer métricas de latencia real (hardware + buffer) desde C11 hacia UI** — Mostrar latencia exacta en milisegundos en la barra inferior y consola maestra. |
| `DSP-19` | `P2-medium` | `agent:c11-dsp-engineer` | Media (3/5) | **3** | **Crear suite de benchmarks C11 nativos para validar CPU < 5% a 128 frames** — Automatizar medición de tiempo de procesamiento por bloque en CI. |
| `DSP-20` | `P3-low` | `agent:c11-dsp-engineer` | Baja (2/5) | **5** | **Soportar carga dinámica de múltiples SoundFonts (.sf2) simultáneos por canal** — Permitir distintos bancos instrumentales por pista en partituras multipista. |
| `DSP-21` | `P3-low` | `agent:c11-dsp-engineer` | Baja (2/5) | **2** | **Documentar ABI FFI completo de tunner_audio_engine.h** — Mantener especificación formal de structs, códigos de error y contratos de memoria. |

---
## E03 - Consola DJ Pro, Stems, Beatgrid y Hardware
- **Agente Experto:** `agent:dj-audio-specialist` | **Etiqueta:** `dj-pro`

| ID | Prioridad | Agente Experto | Importancia | Dificultad (SP) | Título y Descripción |
| :--- | :---: | :--- | :---: | :---: | :--- |
| `DJ-01` | `P1-high` | `agent:dj-audio-specialist` | Alta (4/5) | **5** | **Implementar beatgrid editable manualmente (tap beatgrid, shift, half/double BPM)** — Permitir corregir grids en temas con intro libre o tempo variable. |
| `DJ-02` | `P1-high` | `agent:dj-audio-specialist` | Alta (4/5) | **5** | **Añadir cuantización de Hot Cues y Loops al beatgrid más cercano (Quantize Mode)** — Asegurar disparos perfectamente sincronizados al compás en vivo. |
| `DJ-15` | `P1-high` | `agent:dj-audio-specialist` | Alta (4/5) | **5** | **Implementar modo Split-Cue real enviando Cue al canal L y Master al canal R en auriculares** — Habilitar pre-escucha profesional incluso con una sola salida estéreo. |
| `DJ-18` | `P1-high` | `agent:dj-audio-specialist` | Alta (4/5) | **5** | **Optimizar renderizado de waveform paralela con zoom continuo de 1x a 16x** — Mantener 60/120 FPS con RepaintBoundary y caché de bins espectrales. |
| `DJ-21` | `P1-high` | `agent:dj-audio-specialist` | Alta (4/5) | **5** | **Crear pruebas E2E de mezcla continua de 2 decks con cambios de BPM y loops** — Validar estabilidad prolongada de audio, sincronía y cero regresiones en DJ. |
| `DJ-04` | `P1-high` | `agent:dj-audio-specialist` | Alta (4/5) | **3** | **Añadir 8 Hot Cues por deck con colores configurables y etiquetas personalizadas** — Expandir el sistema actual de cues con persistencia visual y atajos. |
| `DJ-05` | `P1-high` | `agent:dj-audio-specialist` | Alta (4/5) | **3** | **Implementar Auto-Loop de 1/32 a 32 compases con Loop Roll momentáneo** — Habilitar transiciones creativas y bucles precisos sincronizados al BPM. |
| `DJ-10` | `P1-high` | `agent:dj-audio-specialist` | Alta (4/5) | **3** | **Añadir indicador visual de fase y offset de beat entre Deck A y Deck B (Phase Meter)** — Facilitar beatmatching manual preciso en el HUD central. |
| `DJ-12` | `P1-high` | `agent:dj-audio-specialist` | Alta (4/5) | **3** | **Persistir cue points, beatgrids y análisis Camelot por archivo en caché local** — Evitar re-analizar pistas ya cargadas previamente y acelerar carga en decks. |
| `DJ-06` | `P2-medium` | `agent:dj-audio-specialist` | Media (3/5) | **8** | **Mejorar separación 4-Stems (Vocals, Drums, Bass, Other) con filtros espectrales de mayor aislamiento** — Incrementar claridad de aislamiento vocal/percusivo en tiempo real. |
| `DJ-11` | `P2-medium` | `agent:dj-audio-specialist` | Media (3/5) | **8** | **Implementar soporte de controladores MIDI USB externos con mapeo MIDI Learn** — Conectar controladores físicos DJ (jog, faders, pads, knobs) con perfiles guardables. |
| `DJ-03` | `P2-medium` | `agent:dj-audio-specialist` | Media (3/5) | **5** | **Implementar Slip Mode en Deck A y Deck B para scratch y loops sin perder fraseo** — Mantener playhead fantasma en segundo plano durante scratch y loop rolls. |
| `DJ-09` | `P2-medium` | `agent:dj-audio-specialist` | Media (3/5) | **5** | **Endurecer motor de Auto-Mix existente con transiciones armónicas basadas en rueda Camelot** — Mejorar transiciones automáticas respetando compatibilidad tonal y fraseo. |
| `DJ-13` | `P2-medium` | `agent:dj-audio-specialist` | Media (3/5) | **5** | **Implementar grabación de sesión DJ en formato FLAC/WAV 24-bit con cue sheet** — Grabar sets completos con marcas de pista exportables. |
| `DJ-14` | `P2-medium` | `agent:dj-audio-specialist` | Media (3/5) | **5** | **Añadir efectos Beat FX sincronizados al BPM (Echo, Flanger, Phaser, Gater, Vinyl Brake)** — Expandir la cadena de efectos DJ del motor C11 con división rítmica. |
| `DJ-19` | `P2-medium` | `agent:dj-audio-specialist` | Media (3/5) | **5** | **Implementar detección de tonalidad Camelot más precisa para música electrónica y acústica** — Calibrar perfiles cromáticos (Krumhansl/Temperley) con corpus de prueba. |
| `DJ-07` | `P2-medium` | `agent:dj-audio-specialist` | Media (3/5) | **3** | **Añadir control de ganancia y mute independiente por cada stem en tiempo real** — Conectar faders de stems directamente al mezclador de cada deck. |
| `DJ-08` | `P2-medium` | `agent:dj-audio-specialist` | Media (3/5) | **3** | **Implementar Beat Jump (+/- 1, 4, 8, 16 beats) en ambos decks** — Navegación instantánea por fraseo musical sin perder sincronía. |
| `DJ-16` | `P2-medium` | `agent:dj-audio-specialist` | Media (3/5) | **3** | **Mejorar física de inercia del Jog Wheel con ajuste de torque y sensibilidad vinyl/CDJ** — Usar la preferencia jogSensitivity persistida en AUDIO-US-4.3. |
| `DJ-20` | `P3-low` | `agent:dj-audio-specialist` | Baja (2/5) | **3** | **Añadir pre-escucha rápida (Preview Player) al hacer clic derecho o hover en el navegador** — Permitir audicionar tracks en el canal Cue antes de cargarlos en un deck. |
| `DJ-17` | `P3-low` | `agent:dj-audio-specialist` | Baja (2/5) | **2** | **Añadir historial de pistas reproducidas en la sesión DJ con exportación a TXT/M3U** — Generar tracklists automáticos al terminar cada sesión. |

---
## E04 - Afinador Acústico, Detección Polifónica y Temperamentos
- **Agente Experto:** `agent:acoustics-pitch-scientist` | **Etiqueta:** `tuner-acoustics`

| ID | Prioridad | Agente Experto | Importancia | Dificultad (SP) | Título y Descripción |
| :--- | :---: | :--- | :---: | :---: | :--- |
| `TUNER-10` | `P1-high` | `agent:acoustics-pitch-scientist` | Alta (4/5) | **8** | **Optimizar reconocimiento polifónico de acordes en tiempo real en Isolate dedicado** — Mover FFT/Chroma fuera del hilo UI (completa offload pendiente de PERF-US-3.1). |
| `TUNER-01` | `P1-high` | `agent:acoustics-pitch-scientist` | Alta (4/5) | **5** | **Mejorar algoritmo McLeod Pitch Method (MPM) / YIN con interpolación parabólica sub-cent** — Reducir jitter de lectura en notas sostenidas por debajo de ±0.2 cents. |
| `TUNER-09` | `P1-high` | `agent:acoustics-pitch-scientist` | Alta (4/5) | **5** | **Mejorar supresor de ruido ambiental (Noise Gate adaptativo) en entornos ruidosos** — Estimar piso de ruido dinámicamente para evitar falsos positivos en ensayos. |
| `TUNER-18` | `P1-high` | `agent:acoustics-pitch-scientist` | Alta (4/5) | **5** | **Mejorar detección en registros graves (< 50 Hz, bajo de 5 cuerdas / contrabajo)** — Ajustar tamaño de ventana adaptativa (4096 muestras) para B0 = 30.87 Hz. |
| `TUNER-21` | `P1-high` | `agent:acoustics-pitch-scientist` | Alta (4/5) | **5** | **Ampliar corpus de pruebas acústicas doradas con grabaciones reales de instrumentos** — Habilitar y expandir tests de pitch_truth_corpus_test.dart sin skips. |
| `TUNER-02` | `P1-high` | `agent:acoustics-pitch-scientist` | Alta (4/5) | **3** | **Implementar filtro pasa-banda adaptativo por rango de instrumento seleccionado** — Rechazar ruido sub-grave y armónicos parásitos fuera de la tesitura activa. |
| `TUNER-15` | `P1-high` | `agent:acoustics-pitch-scientist` | Alta (4/5) | **3** | **Optimizar consumo de CPU del detector de tono cuando el micrófono está en silencio** — Aplicar modo sleep ligero en el Isolate de pitch tras 2s de silencio continuo. |
| `TUNER-03` | `P2-medium` | `agent:acoustics-pitch-scientist` | Media (3/5) | **5** | **Optimizar modo estroboscópico de alta precisión (0.1 cents) con renderizado a 120 FPS** — Aislar _StrobePainter en RepaintBoundary y eliminar blur innecesario. |
| `TUNER-13` | `P2-medium` | `agent:acoustics-pitch-scientist` | Media (3/5) | **5** | **Añadir modo de práctica de afinación vocal con seguimiento de vibrato y glissando** — Medir velocidad y amplitud de vibrato en Hz y cents sobre melodías. |
| `TUNER-04` | `P2-medium` | `agent:acoustics-pitch-scientist` | Media (3/5) | **3** | **Expandir temperamentos históricos (Pitagórico, Mesotónico, Werckmeister III, Kirnberger)** — Completar tablas de desviación en cents sobre el motor de temperamentos existente. |
| `TUNER-07` | `P2-medium` | `agent:acoustics-pitch-scientist` | Media (3/5) | **3** | **Implementar detector de estabilidad de nota (Hold & Lock) para afinación de cuerdas** — Confirmación visual clara cuando la nota permanece estable ±1 cent por > 600 ms. |
| `TUNER-08` | `P2-medium` | `agent:acoustics-pitch-scientist` | Media (3/5) | **3** | **Añadir gráfica de desviación temporal en cents (Pitch History Graph) configurable** — Visualizar ataque, caída y vibrato con ventana temporal ajustable. |
| `TUNER-12` | `P2-medium` | `agent:acoustics-pitch-scientist` | Media (3/5) | **3** | **Implementar diapasón visual interactivo con síntesis de referencia por cuerda/nota** — Reproducir tono de referencia limpio a través del motor nativo C11. |
| `TUNER-19` | `P2-medium` | `agent:acoustics-pitch-scientist` | Media (3/5) | **3** | **Mejorar detección en registros agudos (> 2000 Hz, flautín / armónicos)** — Evitar errores de octava en frecuencias cercanas a C8 (4186 Hz). |
| `TUNER-06` | `P2-medium` | `agent:acoustics-pitch-scientist` | Media (3/5) | **2** | **Añadir calibración de referencia A4 continua de 415 Hz a 466 Hz con presets rápidos** — Soporte inmediato para afinación barroca (415 Hz), orquestal (442 Hz) y estándar (440 Hz). |
| `TUNER-11` | `P2-medium` | `agent:acoustics-pitch-scientist` | Media (3/5) | **2** | **Añadir soporte de transposición automática para instrumentos en Bb, Eb, F y G** — Mostrar nota escrita y nota de concierto simultáneamente para vientos. |
| `TUNER-17` | `P2-medium` | `agent:acoustics-pitch-scientist` | Media (3/5) | **2** | **Ampliar catálogo de afinaciones alternativas de guitarra, bajo, ukelele y violín** — Incluir Drop D, DADGAD, Open G, 7/8 cuerdas y afinaciones de orquesta. |
| `TUNER-05` | `P3-low` | `agent:acoustics-pitch-scientist` | Baja (2/5) | **5** | **Implementar afinación personalizada por centésimas para instrumentos microtonales** — Permitir escalas custom de 12+ divisiones por octava exportables en JSON. |
| `TUNER-14` | `P3-low` | `agent:acoustics-pitch-scientist` | Baja (2/5) | **3** | **Guardar estadísticas de precisión de afinación por sesión y por instrumento** — Almacenar métricas históricas acotadas sin inflar AppUserSettingsEntity. |
| `TUNER-16` | `P3-low` | `agent:acoustics-pitch-scientist` | Baja (2/5) | **3** | **Añadir indicador visual de armónicos y timbre espectral del instrumento** — Mostrar relación fundamental vs primeros 8 parciales. |
| `TUNER-20` | `P3-low` | `agent:acoustics-pitch-scientist` | Baja (2/5) | **2** | **Añadir modo de contraste alto para uso en escenario con poca luz** — Tema Stage High-Contrast con tipografía gigante legible a 2 metros. |

---
## E05 - Partituras SMuFL, MusicXML, OMR y Editor
- **Agente Experto:** `agent:smufl-notation-architect` | **Etiqueta:** `notation-smufl`

| ID | Prioridad | Agente Experto | Importancia | Dificultad (SP) | Título y Descripción |
| :--- | :---: | :--- | :---: | :---: | :--- |
| `NOTATION-02` | `P1-high` | `agent:smufl-notation-architect` | Alta (4/5) | **8** | **Mejorar motor OMR vectorial para PDFs multipágina con detección de barras de repetición** — Aumentar tasa de acierto en partituras polifónicas y sistemas acoplados. |
| `NOTATION-01` | `P1-high` | `agent:smufl-notation-architect` | Alta (4/5) | **5** | **Soportar importación y exportación completa de MusicXML comprimido (.mxl) con múltiples partes** — Preservar instrumentos, compases compuestos, claves y articulaciones. |
| `NOTATION-16` | `P1-high` | `agent:smufl-notation-architect` | Alta (4/5) | **5** | **Optimizar caché de glifos Bravura para zoom fluido sin re-layout de TextPainter** — Aplicar caché LRU acotado en real_sheet_music_painter.dart (2,222 LOC) y atomizarlo. |
| `NOTATION-20` | `P1-high` | `agent:smufl-notation-architect` | Alta (4/5) | **5** | **Completar pruebas de roundtrip MusicXML -> ScoreTree -> MusicXML sin pérdida de datos** — Habilitar todos los casos de notation_roundtrip_corpus_test.dart sin skips. |
| `NOTATION-07` | `P1-high` | `agent:smufl-notation-architect` | Alta (4/5) | **3** | **Añadir cursor de reproducción suave interpolado por tiempo PPQ 960** — Desacoplar cursor del repintado estático de la partitura usando RepaintBoundary. |
| `NOTATION-15` | `P1-high` | `agent:smufl-notation-architect` | Alta (4/5) | **3** | **Implementar validación automática de compases incompletos o sobrellenados** — Resaltar errores rítmicos y ofrecer autocompletado de silencios. |
| `NOTATION-09` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **8** | **Añadir soporte de tablatura sincronizada para guitarra y bajo junto al pentagrama** — Calcular digitación ergonómica de trastes y cuerdas editable. |
| `NOTATION-03` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **5** | **Implementar reproducción fiel de dinámicas (pp, p, mf, f, ff, crescendo, diminuendo)** — Mapear marcas dinámicas a curvas de velocidad MIDI y ganancia C11. |
| `NOTATION-04` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **5** | **Implementar reproducción de articulaciones (staccato, legato, tenuto, fermata, trino)** — Ajustar duración real y envolvente temporal en ScorePlaybackCoordinator. |
| `NOTATION-05` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **5** | **Añadir soporte de ligaduras de expresión y de prolongación en renderizado SMuFL** — Dibujar curvas Bézier evitando colisiones con plicas y cabezas de nota. |
| `NOTATION-06` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **5** | **Implementar vista de partitura continua (Scroll View) además de vista por páginas** — Facilitar lectura horizontal fluida durante reproducción y edición. |
| `NOTATION-14` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **5** | **Añadir herramienta de entrada rápida por teclado QWERTY y controlador MIDI en el editor** — Flujo de escritura ágil estilo Dorico/MuseScore (duración + altura). |
| `NOTATION-08` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **3** | **Implementar transposición automática de partitura completa o por instrumento** — Actualizar armadura de clave y alteraciones accidentales enarmónicamente. |
| `NOTATION-10` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **3** | **Implementar cifrado americano (Chord Symbols) editable encima del pentagrama** — Soportar importación/exportación de etiquetas <harmony> en MusicXML. |
| `NOTATION-12` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **3** | **Endurecer exportación a PDF vectorial existente con márgenes, paginación y encabezados** — Mejorar canonical_pdf_exporter.dart para partituras de más de 4 páginas. |
| `NOTATION-13` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **3** | **Endurecer exportación a MIDI estándar (.mid) preservando cambios de tempo y compás** — Validar compatibilidad con DAWs externos en canonical_midi_exporter.dart. |
| `NOTATION-18` | `P2-medium` | `agent:smufl-notation-architect` | Media (3/5) | **3** | **Implementar bucle A-B visual directamente arrastrando sobre los compases** — Mejorar estudio de pasajes difíciles con selección táctil/ratón. |
| `NOTATION-11` | `P3-low` | `agent:smufl-notation-architect` | Baja (2/5) | **3** | **Añadir soporte de letra (Lyrics) alineada a notas en MusicXML y editor** — Renderizar sílabas y guiones bajo el pentagrama vocal. |
| `NOTATION-17` | `P3-low` | `agent:smufl-notation-architect` | Baja (2/5) | **3** | **Añadir soporte de claves adicionales (Do en 3ra, Do en 4ta, Percusión)** — Soportar viola, violonchelo, fagot y batería en notación estándar SMuFL. |
| `NOTATION-19` | `P3-low` | `agent:smufl-notation-architect` | Baja (2/5) | **3** | **Añadir vista previa de impresión multi-página con ajuste de tamaño de pentagrama** — Configurar tamaño de papel A4/Letter y escala rastral. |

---
## E06 - Rack Modular, Síntesis Polifónica y Patchbay
- **Agente Experto:** `agent:modular-synth-engineer` | **Etiqueta:** `modular-synth`

| ID | Prioridad | Agente Experto | Importancia | Dificultad (SP) | Título y Descripción |
| :--- | :---: | :--- | :---: | :---: | :--- |
| `MODULAR-11` | `P1-high` | `agent:modular-synth-engineer` | Alta (4/5) | **8** | **Offload de Auto-Tune vocal TD-PSOLA en vivo a Isolate persistente (PERF-US-3.1)** — Eliminar bloqueo del hilo UI en modular_rack_viewmodel.dart con escala y retune speed. |
| `MODULAR-20` | `P1-high` | `agent:modular-synth-engineer` | Alta (4/5) | **5** | **Atomizar rack_unit_card.dart (1,692 LOC) y modular_rack_viewmodel.dart (1,497 LOC)** — Cumplir ARCH-10 y crear pruebas de estabilidad de señal en cadenas modulares. |
| `MODULAR-07` | `P1-high` | `agent:modular-synth-engineer` | Alta (4/5) | **3** | **Implementar guardado y carga de patches completos del Rack Modular en JSON** — Persistir módulos, parámetros y conexiones del Patchbay. |
| `MODULAR-13` | `P1-high` | `agent:modular-synth-engineer` | Alta (4/5) | **3** | **Optimizar SignalBus con guardas hasListener y cero copias innecesarias (PERF-US-5.3)** — Evitar serialización y despacho cuando no hay suscriptores activos. |
| `MODULAR-01` | `P2-medium` | `agent:modular-synth-engineer` | Media (3/5) | **5** | **Implementar módulo LFO sincrónico al BPM maestro con múltiples formas de onda** — Modular parámetros de filtro, pitch y amplitud en tiempo real. |
| `MODULAR-03` | `P2-medium` | `agent:modular-synth-engineer` | Media (3/5) | **5** | **Implementar módulo Filtro Multimodo (LP/BP/HP/Notch) con resonancia auto-oscilante** — Filtro ZDF/SVF estable en todo el rango audible. |
| `MODULAR-04` | `P2-medium` | `agent:modular-synth-engineer` | Media (3/5) | **5** | **Añadir módulo Arpegiador polifónico sincronizado al reloj maestro** — Patrones Up, Down, Up-Down, Random y octavación configurable. |
| `MODULAR-05` | `P2-medium` | `agent:modular-synth-engineer` | Media (3/5) | **5** | **Implementar módulo Secuenciador por pasos (Step Sequencer 16 pasos) en el Rack** — Control de pitch, gate, velocity y probabilidad por paso. |
| `MODULAR-18` | `P2-medium` | `agent:modular-synth-engineer` | Media (3/5) | **5** | **Añadir soporte de polifonía de hasta 16 voces en PolyphonicSynthModal** — Migrar generación de audio al motor nativo C11 eliminando síntesis síncrona en UI. |
| `MODULAR-02` | `P2-medium` | `agent:modular-synth-engineer` | Media (3/5) | **3** | **Añadir módulo Envolvente ADSR visualizable y conectable por CV en SignalBus** — Control táctil interactivo de Attack, Decay, Sustain y Release. |
| `MODULAR-08` | `P2-medium` | `agent:modular-synth-engineer` | Media (3/5) | **3** | **Añadir módulo Osciloscopio / Analizador XY en tiempo real en el Rack** — Diagnóstico visual de forma de onda y correlación estéreo. |
| `MODULAR-14` | `P2-medium` | `agent:modular-synth-engineer` | Media (3/5) | **3** | **Permitir reordenamiento por Drag & Drop de módulos dentro del Rack** — Reorganizar cadena visual y de audio de forma fluida. |
| `MODULAR-16` | `P2-medium` | `agent:modular-synth-engineer` | Media (3/5) | **3** | **Implementar presets de fábrica para cada módulo del Rack** — Acelerar el diseño sonoro con configuraciones musicales listas para usar. |
| `MODULAR-12` | `P3-low` | `agent:modular-synth-engineer` | Baja (2/5) | **8** | **Añadir soporte de armonizador vocal (2 a 4 voces) sobre la entrada de micrófono** — Generar terceras/quintas diatónicas en tiempo real. |
| `MODULAR-09` | `P3-low` | `agent:modular-synth-engineer` | Baja (2/5) | **5** | **Implementar módulo Distorsión / Saturación analógica con oversampling 2x** — Modelado cálido de overdrive/tube sin aliasing digital. |
| `MODULAR-10` | `P3-low` | `agent:modular-synth-engineer` | Baja (2/5) | **5** | **Añadir módulo Chorus / Flanger estéreo para síntesis de pads y guitarras** — Modulación BBD estéreo con control de rate, depth y feedback. |
| `MODULAR-17` | `P3-low` | `agent:modular-synth-engineer` | Baja (2/5) | **5** | **Conectar salidas CV del Rack Modular a parámetros de la Consola DJ** — Habilitar modulación creativa de filtros y FX de Deck A/B desde el Rack. |
| `MODULAR-19` | `P3-low` | `agent:modular-synth-engineer` | Baja (2/5) | **5** | **Mejorar síntesis física de cuerda pulsada (Karplus-Strong) para guitarra y arpa** — Afinación exacta con filtro fractional-delay para registros agudos. |
| `MODULAR-06` | `P3-low` | `agent:modular-synth-engineer` | Baja (2/5) | **3** | **Añadir cables visuales con física catenaria y animación de flujo de señal** — Renderizado ligero en CustomPainter aislado con RepaintBoundary. |
| `MODULAR-15` | `P3-low` | `agent:modular-synth-engineer` | Baja (2/5) | **2** | **Añadir medidor de CPU DSP por módulo en la cabecera de cada RackUnitCard** — Visibilidad inmediata del costo computacional de cada unidad. |

---
## E07 - Bóveda de Medios, Grabador Multipista y Almacenamiento
- **Agente Experto:** `agent:media-storage-engineer` | **Etiqueta:** `media-vault`

| ID | Prioridad | Agente Experto | Importancia | Dificultad (SP) | Título y Descripción |
| :--- | :---: | :--- | :---: | :---: | :--- |
| `VAULT-01` | `P1-high` | `agent:media-storage-engineer` | Alta (4/5) | **5** | **Implementar línea de tiempo multipista con zoom horizontal y vertical fluido** — Aislar TimelineArrangementPainter y _ClipWaveformPainter en RepaintBoundary. |
| `VAULT-02` | `P1-high` | `agent:media-storage-engineer` | Alta (4/5) | **5** | **Añadir herramienta de corte (Split/Razor), fade-in y fade-out por clip** — Edición no destructiva con curvas de fundido lineales y exponenciales. |
| `VAULT-08` | `P1-high` | `agent:media-storage-engineer` | Alta (4/5) | **5** | **Añadir exportación de mezcla multipista en WAV 24-bit, FLAC y MP3 en Isolate** — Usar Pipeline de exportación sin congelar la UI y con progreso real. |
| `VAULT-09` | `P1-high` | `agent:media-storage-engineer` | Alta (4/5) | **5** | **Implementar recuperación automática ante cierres inesperados (Auto-Save de sesión)** — Guardar estado atómico periódico para cero pérdida de trabajo. |
| `VAULT-11` | `P1-high` | `agent:media-storage-engineer` | Alta (4/5) | **5** | **Optimizar caché de miniaturas de waveform en disco para carga instantánea** — Evitar recalcular picos PCM cada vez que se reabre la Bóveda. |
| `VAULT-12` | `P1-high` | `agent:media-storage-engineer` | Alta (4/5) | **5** | **Implementar grabación multipista con compensación automática de latencia de entrada** — Alinear nuevas tomas automáticamente contra el backing track. |
| `VAULT-20` | `P1-high` | `agent:media-storage-engineer` | Alta (4/5) | **5** | **Crear pruebas de estrés de memoria con 50+ clips cargados en la Bóveda** — Validar presupuesto RAM con Float32List y liberación de buffers. |
| `VAULT-16` | `P1-high` | `agent:media-storage-engineer` | Alta (4/5) | **2** | **Limpiar archivos temporales huérfanos de transcodificación al cerrar la app** — Evitar acumulación silenciosa en Directory.systemTemp. |
| `VAULT-14` | `P2-medium` | `agent:media-storage-engineer` | Media (3/5) | **5** | **Implementar modo Punch-In / Punch-Out automático entre marcadores A y B** — Regrabar secciones puntuales con crossfade automático. |
| `VAULT-17` | `P2-medium` | `agent:media-storage-engineer` | Media (3/5) | **5** | **Implementar compresión de proyectos .tunnerproj con assets embebidos** — Empaquetado portable y verificable con checksum. |
| `VAULT-03` | `P2-medium` | `agent:media-storage-engineer` | Media (3/5) | **3** | **Implementar snap a la rejilla (Grid Snap) por compás, beat o libre** — Sincronizado al BPM del proyecto en la línea de tiempo. |
| `VAULT-04` | `P2-medium` | `agent:media-storage-engineer` | Media (3/5) | **3** | **Añadir soporte de normalización de audio no destructiva por clip (-1 dBFS / -14 LUFS)** — Igualar niveles de tomas grabadas sin alterar el archivo original. |
| `VAULT-05` | `P2-medium` | `agent:media-storage-engineer` | Media (3/5) | **3** | **Implementar detección automática de silencio y recorte inteligente (Auto-Trim)** — Limpiar inicios y finales vacíos en grabaciones acústicas. |
| `VAULT-06` | `P2-medium` | `agent:media-storage-engineer` | Media (3/5) | **3** | **Añadir etiquetado, búsqueda por texto, BPM, tonalidad y duración en la Bóveda** — Filtrado instantáneo sobre catálogos grandes de samples y tomas. |
| `VAULT-10` | `P2-medium` | `agent:media-storage-engineer` | Media (3/5) | **3** | **Añadir importación por lotes (Batch Import) de carpetas completas de samples** — Procesamiento en cola en Isolate con reporte de progreso. |
| `VAULT-19` | `P2-medium` | `agent:media-storage-engineer` | Media (3/5) | **3** | **Atomizar media_vault_workspace_modal.dart (actual 1,321 LOC) en sub-paneles <= 700 LOC** — Mejorar mantenibilidad y reducir alcance de rebuilds. |
| `VAULT-13` | `P2-medium` | `agent:media-storage-engineer` | Media (3/5) | **2** | **Añadir metrónomo de conteo (Count-In) configurable de 1 o 2 compases al grabar** — Preparación rítmica limpia antes de iniciar la grabación multipista. |
| `VAULT-07` | `P3-low` | `agent:media-storage-engineer` | Baja (2/5) | **3** | **Implementar carpetas inteligentes y colecciones personalizadas de samples** — Agrupación dinámica por BPM, tonalidad Camelot o instrumento. |
| `VAULT-18` | `P3-low` | `agent:media-storage-engineer` | Baja (2/5) | **3** | **Añadir vista comparativa A/B de mezclas exportadas** — Alternar instantáneamente con igualación de sonoridad. |
| `VAULT-15` | `P3-low` | `agent:media-storage-engineer` | Baja (2/5) | **2** | **Añadir soporte de inversión de fase y ganancia por clip individual** — Alineación de fase en grabaciones con múltiples micrófonos. |

---
## E08 - Suite Pedagógica, Estudios Simulables y Ear Training
- **Agente Experto:** `agent:pedagogy-musicologist` | **Etiqueta:** `pedagogy`

| ID | Prioridad | Agente Experto | Importancia | Dificultad (SP) | Título y Descripción |
| :--- | :---: | :--- | :---: | :---: | :--- |
| `PEDAGOGY-01` | `P1-high` | `agent:pedagogy-musicologist` | Alta (4/5) | **5** | **Implementar evaluación adaptativa de ritmo y afinación en tiempo real sobre partituras** — Calcular precisión en ms y cents contra cada nota esperada del ScoreTree. |
| `PEDAGOGY-06` | `P1-high` | `agent:pedagogy-musicologist` | Alta (4/5) | **5** | **Añadir soporte de modo Minus-One silenciando únicamente el instrumento del estudiante** — Permitir practicar con orquesta/banda completa sin solapamiento. |
| `PEDAGOGY-20` | `P1-high` | `agent:pedagogy-musicologist` | Alta (4/5) | **5** | **Crear pruebas de integración de extremo a extremo del flujo de lección guiada** — Verificar carga de lección, reproducción, evaluación y reporte final. |
| `PEDAGOGY-13` | `P1-high` | `agent:pedagogy-musicologist` | Alta (4/5) | **3** | **Permitir importar cualquier MusicXML como lección interactiva en la Suite Pedagógica** — Integrar con el bus universal Drag & Drop. |
| `PEDAGOGY-16` | `P1-high` | `agent:pedagogy-musicologist` | Alta (4/5) | **3** | **Sincronizar notas resaltadas en el pentagrama con precisión < 10 ms durante práctica** — Alinear clock visual con NativeSequencerFfi. |
| `PEDAGOGY-03` | `P2-medium` | `agent:pedagogy-musicologist` | Media (3/5) | **5** | **Ampliar ejercicios de Ear Training (intervalos, tríadas, séptimas, progresiones)** — Atomizar blind_ear_trainer_modal.dart (1,322 LOC) al expandir el catálogo. |
| `PEDAGOGY-04` | `P2-medium` | `agent:pedagogy-musicologist` | Media (3/5) | **5** | **Implementar dictado melódico y rítmico interactivo con corrección paso a paso** — Feedback inmediato sobre notas erróneas y reproducción comparativa. |
| `PEDAGOGY-05` | `P2-medium` | `agent:pedagogy-musicologist` | Media (3/5) | **5** | **Mejorar los 10 Estudios Simulables con pistas de acompañamiento multipista reales** — Integrar mezcla independiente de batería, bajo, armonía y guía. |
| `PEDAGOGY-10` | `P2-medium` | `agent:pedagogy-musicologist` | Media (3/5) | **5** | **Añadir generador de ejercicios de lectura a primera vista (Sight-Reading) por nivel** — Generación procedural respetando tesitura, tonalidad y figuras rítmicas. |
| `PEDAGOGY-02` | `P2-medium` | `agent:pedagogy-musicologist` | Media (3/5) | **3** | **Añadir modo de práctica lenta automática que incrementa BPM tras 3 ejecuciones limpias** — Progresión pedagógica estructurada desde 60% hasta 100% del tempo objetivo. |
| `PEDAGOGY-07` | `P2-medium` | `agent:pedagogy-musicologist` | Media (3/5) | **3** | **Mejorar reporte PDF pedagógico con gráficas de progreso de afinación y ritmo** — Ejecutar generación PDF en Isolate para cero bloqueos. |
| `PEDAGOGY-09` | `P2-medium` | `agent:pedagogy-musicologist` | Media (3/5) | **3** | **Implementar biblioteca de escalas y modos griegos/exóticos con digitación visual** — Integración directa con diapasón de guitarra y teclado maestro. |
| `PEDAGOGY-11` | `P2-medium` | `agent:pedagogy-musicologist` | Media (3/5) | **3** | **Implementar feedback visual inmediato cuando el estudiante toca fuera de tiempo** — Indicador temprano/tardío en milisegundos sin distraer la lectura. |
| `PEDAGOGY-17` | `P2-medium` | `agent:pedagogy-musicologist` | Media (3/5) | **3** | **Añadir soporte de práctica con teclado virtual para estudiantes sin instrumento físico** — Permitir completar lecciones desde teclado QWERTY o táctil. |
| `PEDAGOGY-19` | `P2-medium` | `agent:pedagogy-musicologist` | Media (3/5) | **3** | **Optimizar cálculo de puntuación pedagógica para evitar picos de CPU al finalizar toma** — Mover evaluación extensa a Isolate.run. |
| `PEDAGOGY-14` | `P3-low` | `agent:pedagogy-musicologist` | Baja (2/5) | **5** | **Implementar modo Call-and-Response para improvisación guiada** — La app propone un motivo melódico y evalúa la respuesta del estudiante. |
| `PEDAGOGY-08` | `P3-low` | `agent:pedagogy-musicologist` | Baja (2/5) | **3** | **Añadir sistema de logros, rachas diarias y metas semanales de práctica** — Almacenamiento local 100% offline con métricas motivacionales. |
| `PEDAGOGY-12` | `P3-low` | `agent:pedagogy-musicologist` | Baja (2/5) | **3** | **Añadir perfiles de estudiante múltiples con historial independiente** — Ideal para docentes y academias usando un mismo equipo. |
| `PEDAGOGY-15` | `P3-low` | `agent:pedagogy-musicologist` | Baja (2/5) | **2** | **Añadir glosario musical interactivo con ejemplos sonoros instantáneos** — Explicaciones claras de teoría, articulaciones y términos italianos. |
| `PEDAGOGY-18` | `P3-low` | `agent:pedagogy-musicologist` | Baja (2/5) | **2** | **Implementar exportación e importación de planes de estudio en JSON** — Compartir rutinas entre profesor y alumno offline. |

---
## E09 - UX/UI, Accesibilidad, Atajos y Fluidez 120 FPS
- **Agente Experto:** `agent:flutter-ux-120fps` | **Etiqueta:** `ux-ui`

| ID | Prioridad | Agente Experto | Importancia | Dificultad (SP) | Título y Descripción |
| :--- | :---: | :--- | :---: | :---: | :--- |
| `UX-01` | `P1-high` | `agent:flutter-ux-120fps` | Alta (4/5) | **5** | **Auditar y completar soporte de lectores de pantalla (Semantics) en todos los controles** — Etiquetas semánticas accesibles en faders, knobs, decks y partituras. |
| `UX-02` | `P1-high` | `agent:flutter-ux-120fps` | Alta (4/5) | **5** | **Implementar navegación completa por teclado (Tab/Shift+Tab/Flechas) en toda la app** — Focus traversal limpio en escritorio sin trampas de foco. |
| `UX-07` | `P1-high` | `agent:flutter-ux-120fps` | Alta (4/5) | **5** | **Completar optimización de CustomPainters, caché de TextPainter y RepaintBoundary (PERF-US-2.4)** — Cerrar pendiente de rendimiento en DjHardwareConsolePainter, DjParallelWaveformPainter y _JogWheelPainter. |
| `UX-15` | `P1-high` | `agent:flutter-ux-120fps` | Alta (4/5) | **5** | **Suspender timers de telemetría 30 Hz cuando las pestañas están ocultas (PERF-US-5.1)** — Cerrar pendiente de eficiencia energética: 0 Hz en UI off-screen manteniendo audio activo. |
| `UX-16` | `P1-high` | `agent:flutter-ux-120fps` | Alta (4/5) | **5** | **Implementar arrastrar archivos externos desde el explorador del SO directamente a cualquier módulo** — Soporte nativo desktop drag-in de WAV/MP3/FLAC/MusicXML/MIDI. |
| `UX-08` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **8** | **Implementar soporte completo de idiomas Español e Inglés (i18n / ARB)** — Externalizar cadenas de UI con cambio dinámico de idioma. |
| `UX-03` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **5** | **Añadir editor visual de atajos de teclado globales con detección de conflictos** — Permitir reasignar Espacio, transporte, cues y navegación con persistencia. |
| `UX-05` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **5** | **Implementar personalización de layout con paneles redimensionables y guardables** — Guardar proporciones del explorador, inspector y consola maestra. |
| `UX-13` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **5** | **Mejorar diseño responsivo en ventanas estrechas y tablets** — Eliminar posibles overflows en resoluciones < 1024 px. |
| `UX-20` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **5** | **Crear pruebas Golden/Visuales para los temas principales en escritorio y móvil** — Prevenir regresiones visuales involuntarias en futuras refactorizaciones. |
| `UX-04` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **3** | **Mejorar paleta de comandos universal (Ctrl+K) con búsqueda difusa (Fuzzy Search)** — Acceso instantáneo a cualquier herramienta, preset o canción. |
| `UX-06` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **3** | **Pulir sistema de Drag & Drop con vista previa fantasma enriquecida (título, BPM, onda)** — Retroalimentación visual clara de compatibilidad al arrastrar entre módulos. |
| `UX-10` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **3** | **Implementar escalado de interfaz (UI Scale 80%–150%) para pantallas 4K y HiDPI** — Ajuste cómodo para monitores ultrawide y laptops compactas. |
| `UX-12` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **3** | **Implementar centro de notificaciones/toasts no intrusivos con historial de errores** — Mostrar advertencias claras (ej. archivo corrupto, xrun) sin bloquear la pantalla. |
| `UX-17` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **3** | **Añadir indicador de estado de recursos (CPU Audio, RAM, Latencia ms) en barra inferior** — Telemetría en vivo ligera actualizada a 1 Hz. |
| `UX-19` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **3** | **Unificar iconografía usando exclusivamente StudioIcon y tokens del Design System** — Eliminar iconos ad-hoc o colores hardcodeados restantes. |
| `UX-18` | `P2-medium` | `agent:flutter-ux-120fps` | Media (3/5) | **2** | **Mejorar contraste y legibilidad de etiquetas pequeñas en Consolas oscuras** — Auditar tamaños de fuente < 10 px y contrastes de texto secundario. |
| `UX-09` | `P3-low` | `agent:flutter-ux-120fps` | Baja (2/5) | **3** | **Añadir tema claro de alto contraste para estudio con luz solar directa** — Extender StudioDesignTokens manteniendo contraste WCAG AA/AAA. |
| `UX-14` | `P3-low` | `agent:flutter-ux-120fps` | Baja (2/5) | **3** | **Añadir onboarding interactivo rápido de 3 pasos para nuevos usuarios** — Guiar configuración inicial de micrófono, dispositivo de salida y perfil de audio. |
| `UX-11` | `P3-low` | `agent:flutter-ux-120fps` | Baja (2/5) | **2** | **Añadir tooltips informativos con el atajo de teclado en cada botón de herramienta** — Acelerar descubrimiento de flujos pro. |

---
## E10 - QA Automatizado, CI/CD, MCP y Documentación
- **Agente Experto:** `agent:qa-ci-security-lead` | **Etiqueta:** `qa-ci-docs`

| ID | Prioridad | Agente Experto | Importancia | Dificultad (SP) | Título y Descripción |
| :--- | :---: | :--- | :---: | :---: | :--- |
| `QA-01` | `P1-high` | `agent:qa-ci-security-lead` | Alta (4/5) | **8** | **Alcanzar cobertura global LCOV >= 90% en lib/core/ y lib/features/ (actual 83.01%)** — Añadir tests en rutas críticas de audio, persistencia, OMR y UI. |
| `QA-03` | `P1-high` | `agent:qa-ci-security-lead` | Alta (4/5) | **5** | **Habilitar ejecución de pruebas de integración Linux Xvfb cubriendo DJ, Afinador y Partituras** — Expandir integration_test/ con escenarios reales de usuario. |
| `QA-04` | `P1-high` | `agent:qa-ci-security-lead` | Alta (4/5) | **5** | **Implementar pipeline de benchmarks de rendimiento en CI con detección de regresiones** — Publicar reporte automático de tiempos de frame, DSP y memoria en cada PR. |
| `QA-07` | `P1-high` | `agent:qa-ci-security-lead` | Alta (4/5) | **5** | **Implementar pruebas de contrato JSON-RPC para todas las herramientas del servidor MCP** — Validar esquemas de entrada/salida y manejo de errores en packages/tunner_mcp. |
| `QA-09` | `P1-high` | `agent:qa-ci-security-lead` | Alta (4/5) | **5** | **Implementar pruebas de fuzzing para parsers de MusicXML, MIDI, ABC y Tunner DSL** — Garantizar cero crashes ante archivos malformados o truncados. |
| `QA-10` | `P1-high` | `agent:qa-ci-security-lead` | Alta (4/5) | **5** | **Añadir pruebas de larga duración (soak test) para detectar fugas de memoria y handles** — Simular 30+ minutos de cambios de pista, grabación y análisis. |
| `QA-21` | `P1-high` | `agent:qa-ci-security-lead` | Alta (4/5) | **5** | **Realizar auditoría final de accesibilidad, rendimiento y audio tras completar las 10 épicas** — Verificación integral previa a release mayor. |
| `QA-02` | `P1-high` | `agent:qa-ci-security-lead` | Alta (4/5) | **3** | **Auditar y estabilizar pruebas de widget sensibles a viewport/scroll en toda la suite** — Evitar fallos intermitentes asegurando ensureVisible y tamaños de superficie consistentes. |
| `QA-14` | `P1-high` | `agent:qa-ci-security-lead` | Alta (4/5) | **3** | **Auditar permisos y sandboxing de acceso a archivos en plataformas móviles y desktop** — Validar path traversal protection en importación, proyecto y MCP. |
| `QA-19` | `P1-high` | `agent:qa-ci-security-lead` | Alta (4/5) | **2** | **Implementar verificación automática de cero referencias a tokens/secretos en repo** — Agregar escaneo ligero en CI junto a verificación de higiene de archivos. |
| `QA-05` | `P2-medium` | `agent:qa-ci-security-lead` | Media (3/5) | **5** | **Añadir análisis estático estricto (reglas extra en analysis_options.yaml) sin warnings** — Endurecer reglas de tipos, async/await y manejo de recursos. |
| `QA-08` | `P2-medium` | `agent:qa-ci-security-lead` | Media (3/5) | **5** | **Optimizar tamaño del binario AOT de tunner_mcp_server (< 8 MB, actual ~11 MB)** — Depurar imports innecesarios en el entrypoint AOT. |
| `QA-12` | `P2-medium` | `agent:qa-ci-security-lead` | Media (3/5) | **5** | **Añadir matriz de compilación CI para Windows, macOS, Linux y Android** — Detectar rupturas de FFI o plugins específicas de cada SO. |
| `QA-13` | `P2-medium` | `agent:qa-ci-security-lead` | Media (3/5) | **5** | **Verificar firma y empaquetado de instaladores Linux (.AppImage/.deb) y Android (.apk/.aab)** — Automatizar artefactos instalables listos para distribución. |
| `QA-06` | `P2-medium` | `agent:qa-ci-security-lead` | Media (3/5) | **3** | **Completar documentación técnica de todos los módulos MCP en docs/03_technical_specifications/** — Mantener trazabilidad 100% alineada con AGENTS.md. |
| `QA-15` | `P2-medium` | `agent:qa-ci-security-lead` | Media (3/5) | **3** | **Centralizar todos los números mágicos DSP restantes en constantes documentadas** — Cumplir regla 5.3 de AGENTS.md en todos los motores de audio. |
| `QA-11` | `P3-low` | `agent:qa-ci-security-lead` | Baja (2/5) | **3** | **Automatizar generación de changelog y notas de release en GitHub Actions** — Publicar releases semánticos estructurados al promover qa -> main. |
| `QA-18` | `P3-low` | `agent:qa-ci-security-lead` | Baja (2/5) | **3** | **Crear guía de contribución y arquitectura para nuevos desarrolladores en docs/** — Acelerar onboarding con setup local, C11, FFI y flujo qa -> main. |
| `QA-20` | `P3-low` | `agent:qa-ci-security-lead` | Baja (2/5) | **3** | **Consolidar reporte de salud técnica mensual automatizado en GitHub Actions** — Métricas de LOC, cobertura, deuda SCC y issues abiertos. |
| `QA-16` | `P3-low` | `agent:qa-ci-security-lead` | Baja (2/5) | **2** | **Actualizar índice maestro de casos de uso (00 a 270+) en docs/02_use_cases/README.md** — Mantener catálogo navegable con enlaces verificados. |
| `QA-17` | `P3-low` | `agent:qa-ci-security-lead` | Baja (2/5) | **2** | **Actualizar índice maestro de ADRs en docs/04_adrs/README.md** — Documentar línea de tiempo de decisiones hasta ADR-0284+. |

