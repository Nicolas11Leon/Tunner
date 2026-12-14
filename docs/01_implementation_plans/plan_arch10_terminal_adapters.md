# Plan ARCH-10: Aislamiento de adaptadores de Terminal OS

- **ID del Plan:** `PLAN-FASE1-ARCH-2026-635`
- **Fase del Proyecto:** Global
- **Estado:** Propuesto
- **ADR Relacionado:** [ADR-0298](../04_adrs/0298_terminal_os_adapter_composition.md)
- **Documento Funcional Base:** [DOC-ARCH-2026-635](../03_technical_specifications/arch10_terminal_adapters.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Retirar dependencias concretas de infraestructura de `lib/core/terminal/`, manteniendo la terminal operativa mediante inyección explícita desde `lib/app/`.

### 1.2 Límites del alcance

- **Incluido:** puertos del kernel; inyección del runner; creación y disposición explícita de adaptadores; composición headless y Flutter; prueba de límite arquitectónico y cobertura de regresión.
- **Excluido:** cambiar comandos, algoritmos DSP, módulos de audio subyacentes y la API del protocolo MCP.

## 2. Dependencias y tecnologías

- Dart/Flutter y paquetes existentes; no se añade dependencia.
- No se introduce FFI nuevo ni cambia el hilo de audio.
- Riesgo principal: ownership/disposición del bridge y compatibilidad del API que consume la UI.

## 3. Pasos

1. Añadir puerto mínimo de Terminal OS en dominio y formalizar fakes para pruebas.
2. Retirar los imports de infraestructura del kernel y handler; inyectar `IHeavyComputeRunner` y la cadena DSP.
3. Construir adaptador concreto en `lib/app/` y cablearlo desde raíces headless y Flutter; transferir al kernel el ciclo de vida del bridge y declarar ownership del kernel DSL.
4. Actualizar callers y pruebas que hoy dependen del constructor por defecto.
5. Añadir/ajustar pruebas de frontera; ejecutar pruebas de terminal, audio, composición y arquitectura, análisis y formato.

## 4. Estrategia de rollback

- **Punto de restauración Git:** `ee741382` (base `qa` del trabajo).
- **Mitigación:** revertir el commit del PR #635; no se altera el formato persistido ni el ABI nativo.

## 5. Criterios de aceptación

- [ ] `lib/core/terminal/` no importa `infrastructure/`, `app/`, `features/` ni `mcp/`.
- [ ] Las raíces de composición inyectan adaptadores y runner explícitamente; ningún fallback crea infraestructura oculta.
- [ ] Disposición de bridge, kernel, cadena DSP y FFI no duplica ni omite liberaciones; ownership queda declarado en composición.
- [ ] No hay SCC nuevos, `FLUTTER_TEST` en `lib/` ni archivos fuente >700 LOC.
- [ ] Pruebas afectadas, `flutter analyze`, formato y CI pasan.
- [ ] PR independiente a `qa` cierra #635.
