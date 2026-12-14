# Especificación técnica ARCH-10: Adaptadores de Terminal OS

## Metadatos del Documento

- **ID del Documento:** `DOC-ARCH-2026-635`
- **Título Oficial:** `Aislamiento de adaptadores de Terminal OS`
- **Estado:** `Review`
- **Fecha de Creación:** `2026-12-13`
- **Última Modificación:** `2026-12-13`
- **Fase Asociada:** `Global`
- **Autor / Revisor Principal:** `Codex / Mantenedor`

## 1. Resumen Ejecutivo

La aplicación Terminal OS coordina audio, DSP, reloj, DSL y trabajo intensivo. Hoy su núcleo de aplicación construye clases concretas de infraestructura y un manejador invoca directamente el ejecutor de isolates. Esta especificación establece que la construcción de adaptadores concretos pertenece a `lib/app/`; `lib/core/terminal/` consume contratos estables y no importa infraestructura, features, composición de aplicación ni MCP.

La migración preserva los comandos, sus resultados, la gestión de recursos y las interfaces públicas usadas por UI y MCP. Las raíces de composición serán responsables de seleccionar implementaciones y de mantener vivo el runtime mientras la terminal las use.

## 2. Contexto del Problema y Justificación Teórica

### 2.1 Planteamiento del Problema

`TunnerOsKernel` actualmente crea `NativeDspFfiBridge`, `StudioMasterDspChain` y `StudioOsAudioKernelBridge`. `AudioDspCommandHandler` importa infraestructura para llamar a `runInBackground` y dispone de una cadena DSP concreta como fallback. Estas dependencias hacen que el núcleo de terminal conozca mecanismos de infraestructura y vuelven implícita la propiedad de recursos.

### 2.2 Fundamento Teórico / Físico / Musical

No aplica: el cambio afecta composición de dependencias y ciclo de vida, no algoritmos musicales ni valores DSP.

## 3. Especificación Funcional Detallada

### 3.1 Comportamiento del Sistema y Requerimientos

- **REQ-01:** Ningún archivo de `lib/core/terminal/` importa un módulo bajo `infrastructure/`, `lib/app/`, `lib/features/` o `lib/mcp/`.
- **REQ-02:** El kernel consume contratos del dominio para puente de audio, ejecución de cómputo, bridge DSP y cadena maestra.
- **REQ-03:** `lib/app/` construye e inyecta implementaciones concretas para las composiciones headless y Flutter.
- **REQ-04:** Si el bench DSP no está configurado, el comando devuelve un error explícito y no crea ni dispone dependencias de forma oculta.
- **REQ-05:** La raíz construye los adaptadores concretos y transfiere al kernel el ciclo de vida del bridge terminal; cada recurso se libera exactamente una vez y los servicios prestados no se disponen desde el kernel.
- **REQ-06:** Se preserva el comportamiento observable de comandos de audio y DSL, incluido el conteo de temporizadores usado por telemetría.
- **REQ-07:** No se añade ningún ciclo SCC de Tarjan, no aparece `FLUTTER_TEST` en `lib/` y los archivos fuente modificados permanecen bajo 700 LOC.

### 3.2 Casos de Borde y Condiciones de Error

- Un bridge de audio ausente permite comandos no dependientes de audio y devuelve un estado explícito en comandos que lo requieren.
- La ausencia de cadena DSP hace fallar `dsp bench` con un resultado de error controlado.
- El cierre repetido de la raíz de composición es idempotente; recursos compartidos se liberan por su propietario único.
- El runner inyectado conserva el comportamiento multiplataforma definido por su implementación (Isolate nativo o ejecución en hilo web).

## 4. Diseño Técnico y Arquitectura de la Solución

### 4.1 Capa de Dominio

`core/terminal/domain` declara el puerto mínimo del puente de kernel y utiliza `IHeavyComputeRunner`, `INativeDspBridge` e `IStudioMasterDspChain` como contratos. Los contratos no conocen timers de infraestructura ni tipos concretos.

### 4.2 Capa de Infraestructura / Datos

`StudioOsAudioKernelBridge`, `NativeDspFfiBridge`, `StudioMasterDspChain` e `IsolateHeavyComputeRunner` permanecen en sus módulos actuales. `lib/app/` construye un adaptador Terminal OS que implementa el puerto y conecta servicios disponibles. La raíz transfiere al kernel el ciclo de vida del bridge; los servicios DSP y el kernel de audio mantienen ownership explícito en su raíz o en el kernel según la configuración.

### 4.3 Capa de Presentación

La UI continúa accediendo al kernel y al contrato de bridge publicado por la raíz de composición. No crea infraestructura de Terminal OS ni llama directamente a hardware.

## 5. Criterios de Rendimiento y Benchmarking

No se introduce trabajo en el camino de renderizado o en callbacks de audio. El bench conserva ejecución mediante el runner inyectado; los límites de iteraciones y bloques existentes permanecen intactos. Sin nuevas dependencias ni asignaciones en el callback de audio.

## 6. Plan de Pruebas y Validación (QA)

- [ ] Pruebas unitarias del kernel con fakes de dominio y errores de dependencias ausentes.
- [ ] Pruebas del adaptador de aplicación, temporizadores, forwarding y disposición.
- [ ] Pruebas de integración de composición headless y comandos DSP/DSL.
- [ ] Prueba de arquitectura que prohíbe imports de infraestructura/features/app/MCP desde `core/terminal`.
- [ ] Grafo Tarjan, límite LOC, ausencia de `FLUTTER_TEST`, `flutter analyze` y suite afectada.

## 7. Referencias Técnicas

1. `AGENTS.md`, sección de Clean Architecture e inversión de dependencias.
2. `docs/01_implementation_plans/BACKLOG_MAESTRO_205_ISSUES_TUNNER.md`, ARCH-10 / #635.
3. `IHeavyComputeRunner` y puertos DSP existentes en `lib/core/**/domain/`.
