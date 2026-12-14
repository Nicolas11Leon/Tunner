# Contratos JSON-RPC para todas las herramientas MCP

## Metadatos del Documento

- **ID del Documento:** `DOC-QA-2026-007`
- **Título Oficial:** Contratos JSON-RPC del catálogo completo de herramientas MCP
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 4
- **Autor / Revisor Principal:** Mantenedor de Tunner

## 1. Resumen Ejecutivo

Las pruebas actuales cubren mensajes de protocolo y herramientas representativas, pero no comprueban el contrato que expone el perfil completo del servidor. Esta especificación define una suite de contrato que recorre cada descriptor registrado y valida los errores de entrada de forma segura, sin ejecutar operaciones válidas con efectos externos.

## 2. Contexto del Problema y Justificación

### 2.1 Planteamiento del Problema

El registro predeterminado compone 23 módulos con muchas herramientas. Las pruebas existentes usan registros reducidos o cubren subconjuntos funcionales; una herramienta puede perder metadatos, un schema puede quedar incoherente o el dispatcher puede responder mal para un nombre específico sin que una prueba representativa lo detecte.

### 2.2 Fundamento del Contrato

JSON-RPC 2.0 correlaciona toda respuesta a solicitud mediante el mismo `id`; errores de parámetros usan `-32602`. MCP separa errores de protocolo (`error`) de errores de ejecución de herramienta (`result.isError`). La suite debe conservar esa distinción.

## 3. Especificación Funcional Detallada

### 3.1 Requerimientos

- **REQ-01:** `tools/list` contiene una sola entrada por cada herramienta del bootstrap completo.
- **REQ-02:** cada descriptor expone nombre, descripción y `inputSchema` de tipo `object`; cada campo requerido existe en `properties`. Un `outputSchema` opcional, cuando se publica, también debe ser un objeto serializable.
- **REQ-03:** para cada nombre expuesto, `tools/call` con `arguments` que no sea objeto devuelve `-32602`, conserva el `id` y no llama al handler.
- **REQ-04:** para cada campo requerido, una llamada que omite ese campo produce un error de herramienta MCP (`isError: true`) con el `id` original.
- **REQ-05:** las respuestas de éxito y error del protocolo se pueden codificar y decodificar como JSON-RPC 2.0.
- **REQ-06:** las pruebas no invocan argumentos válidos sobre herramientas del bootstrap, porque algunas modifican workspace, archivos, instrumentos o estado de audio.
- **REQ-07:** cada propiedad cuyo tipo primitivo soporta el validador recibe un valor del tipo contrario y debe producir un error de herramienta que identifique el parámetro.

### 3.2 Casos de Borde y Condiciones de Error

- Registro vacío o duplicado: los asserts distinguen catálogo vacío y nombres repetidos.
- Schema sin `required`: se valida el contrato de envelope sin ejecutar la herramienta.
- `arguments` ausente, `null`, lista o escalar: la prueba genérica de dispatcher verifica el rechazo antes del handler.
- Campo requerido no declarado en `properties`: fallo de contrato del descriptor.

## 4. Diseño Técnico y Arquitectura

### 4.1 Capa de Dominio

Sin cambios en entidades de dominio o validadores.

### 4.2 Capa de Infraestructura / Datos

La fixture usa `TunnerMcpBootstrap.createRegistry` con perfil completo y `headlessOnly`, un directorio temporal y `NoOpStudioLogger`. Las pruebas envían `McpJsonRpcRequest` directamente a `McpDispatcher`, por lo que no dependen de canales del sistema operativo ni hacen I/O de transporte.

### 4.3 Capa de Presentación

Sin cambios.

## 5. Criterios de Rendimiento y Benchmarking

- El recorrido cuesta `O(T + P)`, donde `T` es el número de herramientas y `P` el total de propiedades requeridas.
- Las pruebas no procesan audio, no lanzan procesos externos y limpian el workspace temporal.

## 6. Plan de Pruebas y Validación

- [ ] Catálogo completo, unicidad y descriptor de schema.
- [ ] Error de envelope para cada nombre de herramienta.
- [ ] Omisión de cada parámetro requerido y separación entre error MCP y JSON-RPC.
- [ ] Casos existentes de protocolo, transporte y módulos MCP.
- [ ] Analyzer y CI del repositorio.

## 7. Referencias Técnicas

1. JSON-RPC 2.0: https://www.jsonrpc.org/specification
2. [Plan QA-07](../01_implementation_plans/plan_qa07_jsonrpc_contracts.md)
3. [UC-812](../02_use_cases/812_uc_qa07_all_mcp_jsonrpc_contracts.md)
4. [ADR-0323](../04_adrs/0323_qa07_mcp_jsonrpc_contracts.md)
