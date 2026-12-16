# UC-210: Auditar y reutilizar constantes DSP documentadas

## Actor y objetivo

**Actor principal:** mantenedor de motores de audio. **Objetivo:** identificar un parámetro de diseño DSP por nombre, unidad y fundamento, y mantener su uso consistente entre el catálogo y el algoritmo.

## Diagrama de casos de uso

```mermaid
flowchart LR
  Maintainer["Mantenedor"] --> Audit(("Auditar parámetro DSP"))
  Audit --> Catalog(("Consultar catálogo"))
  Audit --> Preserve(("Preservar valor efectivo"))
  Preserve --> Validate(("Validar regresión"))
```

## Diagrama de secuencia

```mermaid
sequenceDiagram
  actor M as Mantenedor
  participant S as Especificación DSP
  participant C as Catálogo de constantes
  participant E as Motor DSP
  participant T as Suite de regresión
  M->>S: Clasifica literal y requisito
  S->>C: Define nombre, unidad y derivación
  C->>E: Proporciona valor constante idéntico
  E->>T: Ejecuta camino existente
  T-->>M: Confirma equivalencia o reporta regresión
```

## Precondiciones

- El parámetro se clasifica como algorítmico y no como dato de formato, nota musical o coeficiente de fórmula.
- Existe una implementación y referencia de regresión para el motor afectado.

## Flujo principal

1. Buscar el literal y sus usos.
2. Documentar magnitud, unidad, intervalo y fundamento.
3. Declarar la constante con nombre semántico.
4. Reemplazar solamente usos del mismo significado.
5. Ejecutar pruebas y confirmar valor de salida sin cambio.

## Flujos alternativos y errores

- Si un literal codifica un estándar o formato, se conserva junto al parser/serializador y se anota la clasificación.
- Si el fundamento no puede justificarse con el comportamiento actual, se deja pendiente y se abre investigación; no se inventa una derivación.
- Si cambia la salida, se revierte la sustitución y se revisa la constante antes de continuar.

## Postcondiciones

- El parámetro migrado tiene un único nombre semántico y explicación.
- Los valores, muestras procesadas y contratos externos permanecen sin cambios.
