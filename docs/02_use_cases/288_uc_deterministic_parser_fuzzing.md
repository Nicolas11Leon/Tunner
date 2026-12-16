# UC-288: Fuzzear parsers musicales con entradas deterministas

- **ID del Caso de Uso:** UC-288-QUALITY-ASSURANCE-PARSER-FUZZING
- **Actor Principal:** Mantenedor del repositorio / CI
- **Actores Secundarios:** Parsers MusicXML, MIDI, ABC y Tunner DSL
- **Estado:** Review
- **Issue:** [QA-09 / #814](https://github.com/Nicolas11Leon/Tunner/issues/814)

## 1. Descripción Breve y Propósito

Verificar que los cuatro parsers acepten resultados válidos o rechacen claramente las entradas malformadas, sin crashear ante truncamientos y mutaciones reproducibles.

## 2. Diagrama de Caso de Uso

```mermaid
flowchart LR
    M[Mantenedor / CI] --> F((UC-288 Ejecutar fuzzing determinista))
    subgraph Local[Tunner local y offline]
      F --> G[Generador de mutaciones acotado]
      G --> X[Parser MusicXML]
      G --> I[Parser MIDI]
      G --> A[Parser ABC]
      G --> D[Parser Tunner DSL]
      X --> V[Validar resultado o error de formato]
      I --> V
      A --> V
      D --> V
      V --> R[Reporte reproducible para CI]
    end
```

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones

1. El test runner del proyecto y sus dependencias fijadas están disponibles.
2. Las cuatro APIs de parseo y semillas mínimas locales están compiladas.
3. La semilla inicial y límites del corpus están definidos en la prueba.

### 3.2 Postcondiciones

1. Todas las entradas generadas se procesaron dentro del tamaño/iteraciones definidos.
2. Cada resultado exitoso cumple invariantes básicos y cada rechazo es un error de formato permitido.
3. Todo error inesperado identifica formato, mutación y semilla para poder reproducirse.

## 4. Diagrama de Flujo y Secuencia

```mermaid
sequenceDiagram
    autonumber
    actor CI as Mantenedor / CI
    participant T as Test de fuzzing
    participant G as PRNG y mutador determinista
    participant P as Parser seleccionado
    participant V as Validador de resultado
    CI->>T: Ejecutar suite con seed fijo
    T->>G: Crear semilla válida y mutaciones acotadas
    loop Cada entrada del corpus
      G-->>T: Entrada truncada o mutada
      T->>P: parse(input)
      alt Parseo válido
        P-->>V: Resultado musical / AST
        V-->>T: Invariantes satisfechas
      else Entrada malformada
        P-->>T: Error de formato documentado
      else Defecto inesperado
        P-->>T: Excepción o resultado inválido
        T-->>CI: Fallo reproducible con formato y seed
      end
    end
    T-->>CI: Suite terminada en límite fijo
```

## 5. Flujo Principal de Eventos

1. CI inicia la suite determinista.
2. El test construye seeds mínimos válidos y mutaciones acotadas por cada formato.
3. Cada entrada se entrega al parser correspondiente sin I/O ni servicios externos.
4. El test acepta un resultado que cumple invariantes o un error de formato previsto.
5. El reporte informa cualquier entrada que arroje excepción inesperada.

## 6. Flujos Alternativos y Excepciones

- **A1, semilla inválida:** el test falla antes de mutar; no se atribuye al parser una entrada base defectuosa.
- **A2, mutación produce formato válido:** se valida el resultado con invariantes en vez de exigir rechazo.
- **E1, parser lanza error de formato documentado:** se cuenta como rechazo seguro y el corpus continúa.
- **E2, excepción inesperada, resultado inválido o límite excedido:** el test falla con seed/caso; se reduce la entrada y se crea una regresión antes del fix.

## 7. Criterios de Calidad

- La misma semilla produce el mismo orden y bytes de entrada en cada ejecución.
- Memoria de entrada <= 16 KiB por caso; volumen fijo por formato.
- Cobertura explícita de MusicXML, MIDI, ABC y Tunner DSL.
- Sin nuevas dependencias, red, temporizadores o I/O en producción.
