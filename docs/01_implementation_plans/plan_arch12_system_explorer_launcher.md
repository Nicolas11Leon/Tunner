# Plan ARCH-12: Puerto de launcher para el explorador del sistema

- **ID del Plan:** `PLAN-FASE1-ARCH-2026-636`
- **Fase del Proyecto:** Global
- **Estado:** Propuesto
- **ADR Relacionado:** [ADR-0299](../04_adrs/0299_system_explorer_launcher_port.md)
- **Documento Funcional Base:** [DOC-ARCH-2026-636](../03_technical_specifications/arch12_system_explorer_launcher.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario

Separar la petición de abrir el explorador del sistema de la selección de comando por plataforma, manteniendo intacta la validación de rutas del workspace.

### 1.2 Límites del alcance

- **Incluido:** contrato de launcher puro, implementación de proceso, inyección en la raíz de composición y pruebas deterministas.
- **Excluido:** crear `IFilePickerPort`; `IPlatformFileGateway.pickFile()` ya cubre esa capacidad. No cambiar selección de archivos ni la política de sandbox.

## 2. Dependencias y tecnologías

- Dart/Flutter y `dart:io` existentes; sin nuevas dependencias.
- Proceso detached en infraestructura; no afecta el hilo UI ni callbacks de audio.
- Riesgo: mantener igual la conducta en las tres plataformas soportadas y no abrir rutas fuera del workspace.

## 3. Pasos

1. Añadir `ISystemExplorerLauncher` puro en dominio y tests de contrato.
2. Implementar `ProcessSystemExplorerLauncher` en infraestructura y delegar desde el repositorio.
3. Inyectar la implementación desde `StudioCompositionRoot` y actualizar fakes/tests.
4. Añadir pruebas de error, ruta raíz, archivo/directorio y prueba de frontera de arquitectura.
5. Ejecutar pruebas de sistema de archivos, import graph, analyzer, formato y límites de LOC.

## 4. Estrategia de rollback

- **Punto de restauración Git:** `ee741382` (base `qa`).
- **Mitigación:** revertir el commit del PR #636; se conserva el comportamiento anterior sin cambios de formato o datos.

## 5. Criterios de aceptación

- [ ] El repositorio no selecciona comandos por plataforma ni inicia procesos.
- [ ] Rutas que recibe el launcher permanecen confinadas al workspace.
- [ ] Las pruebas no ejecutan procesos reales y validan éxito/error.
- [ ] `IPlatformFileGateway` queda como puerto de selección de archivos sin duplicados.
- [ ] Sin SCC nuevos, sin `FLUTTER_TEST` en `lib/`, cada fuente modificada <=700 LOC.
- [ ] `flutter analyze`, pruebas afectadas y CI pasan; PR independiente a `qa` cierra #636.
