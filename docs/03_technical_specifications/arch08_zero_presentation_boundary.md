# DOC-ARCH-08: límite cero entre presentación y adaptadores

- **ID del Documento:** DOC-ARCH-2026-629
- **Título Oficial:** Cero excepciones de presentación a datos e infraestructura
- **Estado:** Review
- **Fecha de Creación:** 2026-12-13
- **Última Modificación:** 2026-12-13
- **Fase Asociada:** Fase 1
- **Autor / Revisor Principal:** Codex

## 1. Resumen ejecutivo
La capa de presentación debe depender de contratos y modelos de dominio, no de adaptadores concretos de almacenamiento, hardware o plataforma. La línea base de `qa` ya satisface ese límite; este cambio hace explícita la ausencia total de excepciones y protege el resultado ante futuras modificaciones.

## 2. Contexto

### 2.1 Problema
Una allowlist de deuda permite aprobar dependencias presentation-to-data aunque el gate solo pretenda bloquear violaciones nuevas. ARCH-08 requiere que la deuda de esa regla llegue a cero y permanezca en cero.

### 2.2 Fundamento arquitectónico
La inversión de dependencias dirige los detalles externos hacia contratos estables. La presentación solicita trabajo mediante interfaces; el composition root construye adaptadores y los inyecta. Así, la UI puede probarse sin acoplarse a almacenamiento, plugins o infraestructura.

## 3. Requisitos
- **REQ-01:** no debe existir ninguna violación `presentationBoundary` en el grafo actual.
- **REQ-02:** la allowlist no debe contener entradas `presentationBoundary`.
- **REQ-03:** una regresión en imports o en la allowlist debe fallar en CI.
- **REQ-04:** el cambio no debe modificar código de producción ni introducir ciclos SCC.

## 4. Diseño técnico
La prueba de arquitectura consultará el reporte completo y verificará que el conjunto de violaciones de presentación esté vacío. Una segunda aserción inspeccionará las claves de deuda registradas y fallará ante una futura excepción de esa regla. El analyzer existente conserva la detección de imports relativos, `package:` y dependencias de `data/` o `infrastructure/`.

## 5. Rendimiento y límites
El cambio solo se ejecuta en pruebas/CI. No añade trabajo en tiempo de ejecución, memoria de aplicación ni dependencias.

## 6. QA
- Ejecutar `flutter test --no-pub test/core/architecture/import_graph/import_graph_architecture_test.dart`.
- Ejecutar `flutter analyze --no-pub`.
- Confirmar `git diff --check`, formato y ausencia de ciclos Tarjan nuevos.

## 7. Referencias
- [AGENTS.md](../../AGENTS.md), sección 3.2, disciplina de Clean Architecture.
- Issue [#629 ARCH-08](https://github.com/Nicolas11Leon/Tunner/issues/629).

## 8. Resultados observados
La prueba `test/core/architecture/import_graph/import_graph_architecture_test.dart` pasa (13 casos); `flutter analyze --no-pub` no reporta problemas. El reporte del grafo confirma cero violaciones `presentationBoundary`, la allowlist no contiene excepciones de presentación y Tarjan no encuentra SCC nuevos. Estas aserciones ahora se ejecutan en CI.
