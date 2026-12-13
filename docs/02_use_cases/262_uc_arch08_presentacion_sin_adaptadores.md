# UC-262: verificar presentación sin dependencias de adaptadores

## Actor
Contribuidor que modifica la capa de presentación.

## Diagrama de casos de uso
```mermaid
flowchart LR
  Dev[Contribuidor] --> Edit[Modificar presentación]
  Edit --> Gate((Ejecutar gate de arquitectura))
  Gate --> Pass((Aprobar sin deuda de límites))
  Gate --> Fail((Mostrar imports prohibidos))
  Fail --> Edit
```

## Diagrama de secuencia
```mermaid
sequenceDiagram
  actor Dev as Contribuidor
  participant CI as CI / ARCH-07
  participant Graph as ImportGraphAnalyzer
  participant Debt as Allowlist de deuda
  Dev->>CI: Ejecuta pruebas de arquitectura
  CI->>Graph: Analiza imports de lib/
  Graph->>Debt: Consulta excepciones conocidas
  Debt-->>Graph: No hay excepciones presentationBoundary
  Graph-->>CI: Reporte de dependencias
  alt Sin imports presentation -> data/infrastructure
    CI-->>Dev: Gate aprobado
  else Aparece dependencia o allowlist
    CI-->>Dev: Gate falla con archivo y destino
  end
```

## Precondiciones
- El árbol de fuentes y la allowlist están presentes.
- Las dependencias del proyecto están preparadas.

## Flujo principal
1. El contribuidor ejecuta la prueba ARCH-07.
2. El analizador inspecciona imports de los archivos de presentación.
3. La suite verifica que no haya violaciones ni excepciones declaradas.
4. CI permite continuar si ambas condiciones se cumplen.

## Flujos alternativos y de error
- **E1, import prohibido:** el test reporta archivo y destino para orientar la inversión por interfaz/composition root.
- **E2, excepción añadida a allowlist:** el test falla aunque la nueva dependencia haya quedado silenciada.
- **E3, error de entorno de Flutter:** preparar dependencias conforme al workflow antes de atribuir el fallo al grafo.

## Postcondiciones
- La rama conserva cero excepciones presentationBoundary o la verificación bloquea su integración.
