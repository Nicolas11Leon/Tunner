# Caso de Uso 253: Separación Estricta de Infraestructura Fuera del Dominio (ARCH-09)

- **ID del Caso de Uso:** `UC-253`
- **Componente:** Arquitectura Limpia (`lib/domain` vs `lib/data` / `lib/infrastructure`)
- **Estado:** Aprobado / Implementado

---

## 1. Resumen y Propósito
Garantizar que la capa de dominio (`lib/**/domain/`) permanezca 100% pura, desacoplada de `dart:isolate`, `package:crypto`, `package:pdf` y cualquier detalle de infraestructura, cumpliendo el principio arquitectónico `ARCH-09`.

---

## 2. Diagramas de Casos de Uso (Mermaid)

```mermaid
flowchart TD
    Presentation[Presentation / MCP Module] -->|Orchestrates Isolate / PDF / Crypto| DataLayer[Data & Infrastructure Layer]
    DataLayer -->|Pure Data / DTOs / Callbacks| DomainLayer[Domain Layer (Pure Dart)]
    style DomainLayer fill:#d4edda,stroke:#28a745
    style DataLayer fill:#d1ecf1,stroke:#17a2b8
    style Presentation fill:#fff3cd,stroke:#ffc107
```

---

## 3. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
    participant UI as Presentation / Caller
    participant Data as Data Layer (Isolate/PDF/Crypto)
    participant Domain as Domain Layer (Pure DSP/Entities)

    UI->>Data: Request heavy computation / PDF export / hashing
    Data->>Domain: Execute pure domain logic / calculation
    Domain--returns-->Data: Pure result / data objects
    Data->>Data: Run Isolate.run / build PDF / SHA-256 hash
    Data--returns-->UI: Final artifact / processed result
```

---

## 4. Precondiciones, Flujo Principal y Postcondiciones

- **Precondiciones:** El motor requiere procesamiento pesado en segundo plano (`Isolate`), serialización PDF o sellado criptográfico.
- **Flujo Principal:** 
  1. El componente de presentación o CLI invoca el servicio en la capa `data`.
  2. La capa `data` gestiona el Isolate o la dependencia externa (`crypto`/`pdf`).
  3. La lógica de negocio y entidades puras residen intactas en `domain`.
- **Postcondiciones:** Dominio libre de dependencias de plataforma o infraestructura; arquitectura 100% testeable y modular.
