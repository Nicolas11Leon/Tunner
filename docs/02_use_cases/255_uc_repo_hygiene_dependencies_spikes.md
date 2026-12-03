# Caso de Uso 255: Higiene del Repositorio, Auditoría de Dependencias y Spikes DSP

- **ID del Caso de Uso:** `UC-255`
- **Fase Asociada:** Fase 3 / Auditoría General
- **Estado:** Aprobado

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    Developer["Desarrollador / Agente AI"] --> CheckHygiene["Verificar Higiene del Repo (AGENTS.md único, sin .so huérfanos)"]
    Developer --> AuditDeps["Auditar Dependencias (flutter pub outdated, record 7, xml 7)"]
    Developer --> RunBenchmarks["Ejecutar Spikes y Benchmarks con Stopwatch (DOC-07)"]
    Developer --> VerifyTests["Ejecutar flutter test & flutter analyze"]
    CheckHygiene --> Success["Commit Local Limpio sin Push"]
    AuditDeps --> Success
    RunBenchmarks --> Success
    VerifyTests --> Success
```

---

## 2. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
    participant Agent as Agente AI
    participant Repo as Repositorio Tunner
    participant Test as Flutter Test VM

    Agent->>Repo: Inspeccionar AGENTS.md y archivos residuales
    Repo-->>Agent: Estructura limpia confirmada
    Agent->>Repo: Ejecutar flutter pub outdated
    Repo-->>Agent: Reporte de versiones menores y mayores (`record 7`, `xml 7`)
    Agent->>Test: Ejecutar a2_us_8_7_hygiene_and_spikes_test.dart
    Test-->>Agent: PASS (0 errores)
    Agent->>Test: Ejecutar a2_us_8_7_dsp_benchmarks_test.dart (Stopwatch)
    Test-->>Agent: PASS con cifras exactas medidas
    Agent->>Repo: Registrar spikes 006 a 009 y ADR 0270
    Agent->>Repo: git commit -m "chore(arch): A2-US-8.7 repo hygiene, dependency audit and DSP spikes (#380)"
```

---

## 3. Precondiciones y Postcondiciones
- **Precondiciones:** Trabajo en worktree `/tmp/tunner-wt-8-7`.
- **Postcondiciones:** Documentación completa en `docs/`, tests pasando al 100%, código formateado y commit local registrado.
