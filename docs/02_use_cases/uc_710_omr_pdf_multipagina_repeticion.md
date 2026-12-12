# UC-710: Importar PDF vectorial por páginas con repeticiones

- **Actor:** músico; **Fase:** 4; **Issue:** #710.

## Caso de uso
```mermaid
flowchart LR
  M[Músico] --> I[Importar PDF]
  M --> O[Configurar rango y repetición]
  O --> I
  I --> P[Reconocer páginas vectoriales]
  P --> S[Conservar o expandir repeticiones]
```

## Secuencia
```mermaid
sequenceDiagram
  actor M as Músico
  participant U as Importador
  participant P as Parser PDF
  participant O as Motor OMR
  M->>U: Archivo y opciones
  U->>P: Importar rango y política
  P->>P: Resolver referencias clásicas o comprimidas y recursos heredados
  loop Cada página seleccionada
    P->>O: Primitivas de la página
    O-->>P: Compases y marcas
  end
  P->>P: Conservar o expandir
  P-->>U: Partitura y advertencias
  U-->>M: Resultado
```

## Precondiciones
Archivo PDF vectorial local legible y rango válido.

## Postcondiciones
Compases en orden de páginas con su página de origen y política de repetición aplicada, o error explícito sin resultado fabricado.

## Flujo principal
1. El músico selecciona archivo y opciones.
2. El parser resuelve el árbol PDF y procesa las páginas seleccionadas en orden.
3. El OMR reconoce compases y marcas; la política conserva o expande.
4. El resultado y sus advertencias se presentan al músico.

## Flujos alternativos y errores
- Rango inválido: error antes de la importación.
- Página sin pentagrama: advertencia; otras páginas válidas pueden importarse.
- Árbol o stream incompatible, cifrado o sin música vectorial: error o advertencia explícita, sin inventar notas.
- Símbolos ambiguos, casillas y saltos: no se garantiza reconocimiento.
