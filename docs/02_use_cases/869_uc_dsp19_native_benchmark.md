# UC-869 — Medir procesamiento nativo

## Actor y objetivo
CI ejecuta el benchmark para detectar exceso del presupuesto de CPU.

## Diagrama de casos de uso
~~~mermaid
flowchart LR
  CI[CI] --> B((Medir bloques))
  B --> R((Evaluar presupuesto))
~~~

## Secuencia
~~~mermaid
sequenceDiagram
  participant CI
  participant B as Benchmark
  participant D as DSP y secuenciador
  CI->>B: Ejecutar
  loop Cinco rondas
    B->>D: Procesar bloques
    D-->>B: Resultado
  end
  B-->>CI: Mediana y estado
~~~

## Precondiciones
Compilador C11 y fuentes disponibles.

## Flujo principal
Compilar, ejecutar las cargas y comparar la mediana con el presupuesto.

## Flujos alternativos y de error
Un fallo de reloj, inicialización o presupuesto produce una salida distinta de cero.

## Postcondiciones
CI dispone del resultado y del código de salida.
