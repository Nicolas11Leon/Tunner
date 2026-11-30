# ADR 0213: Modo Strict del Analizador Dart y Seguridad Estatica (Auditoria v2 - Fase P0)

- **Estado:** Aprobado
- **Fecha:** 2026-11-29
- **Autor:** Equipo Tunner
- **Documento Base:** [DOC-AUDIT-2026-002](../05_audits/2026-11-29_auditoria_forense_integral_v2.md) y [PLAN-GLOBAL-AUDIT2-2026-001](../05_implementation_plans/plan_audit_v2_master_stability_truth_and_mcp_composer.md)

---

## 1. Contexto

En `DOC-AUDIT-2026-002` (`DEP-02`) se identifico que la configuracion base de `analysis_options.yaml` permitia casts implicitos desde `dynamic`, inferencias de tipo debiles, tipos genericos crudos, llamadas sobre `dynamic` y futuros descartados dentro de metodos sincronos. Esta permisividad fue causa raiz de fallos de deserializacion y perdida silenciosa de errores (`SEC-05`, `SEC-08`).

---

## 2. Decision

Activar de manera permanente e incondicional en `analysis_options.yaml`:
1. `analyzer.language.strict-casts: true`
2. `analyzer.language.strict-inference: true`
3. `analyzer.language.strict-raw-types: true`
4. `linter.rules.discarded_futures: true`
5. `linter.rules.avoid_dynamic_calls: true`

Proteger esta politica mediante la prueba de arquitectura `test/core/architecture/a2_us_0_11_strict_analyzer_options_test.dart`, impidiendo regresiones o supresiones globales en `analyzer.errors`.

---

## 3. Consecuencias

### 3.1 Positivas
- Obliga a todo el equipo y agentes a realizar narrowing de tipos explicito sobre datos JSON/IPC/persistencia y a documentar toda operacion fire-and-forget con `unawaited(...)`.
- Mejora la seguridad en tiempo de compilacion AOT (`dart build cli` y releases nativos).

### 3.2 Compromisos y Mitigaciones
- Requiere tipar colecciones, fakes de test y payloads de serializacion (`Map<String, Object?>` / `List<Object?>`) de forma explicita en todo codigo nuevo.
