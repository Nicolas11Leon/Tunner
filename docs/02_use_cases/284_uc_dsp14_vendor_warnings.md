# UC-284: compilar el motor nativo sin warnings de terceros

## Actor
Desarrollador o pipeline de integración continua que compila el motor de audio C11.

## Diagrama de casos de uso
```mermaid
flowchart LR
  Dev[Desarrollador / CI] --> Build((Compilar motor C11))
  Build --> Strict((Mantener -Wall y -Wextra))
  Build --> Vendor((Incluir miniaudio vendorizado))
  Vendor --> Scoped((Aislar dos diagnósticos conocidos))
  Scoped --> Clean((Restaurar diagnósticos y validar salida limpia))
```

## Diagrama de secuencia
```mermaid
sequenceDiagram
  actor CI as Desarrollador / CI
  participant CMake
  participant TU as Unidad C Tunner
  participant MA as miniaudio.h
  CI->>CMake: build con -Wall -Wextra
  CMake->>TU: compilar fuente C11
  TU->>TU: push del estado diagnóstico
  TU->>MA: incluir cabecera vendorizada
  MA-->>TU: warnings conocidos dentro del intervalo acotado
  TU->>TU: pop restaura diagnóstico
  TU-->>CMake: unidad sin warnings propios silenciados
  CMake-->>CI: build limpio o error de compilación
```

## Precondiciones
- El motor nativo se configura mediante CMake.
- GCC o Clang procesa la inclusión de miniaudio.

## Flujo principal
1. CI configura CMake con las opciones estrictas existentes.
2. El compilador procesa código propio bajo `-Wall -Wextra`.
3. La inclusión de miniaudio usa una supresión acotada para los dos diagnósticos del proveedor reproducidos.
4. El estado se restaura al salir de la cabecera.
5. CI confirma que el target compila sin warnings.

## Flujos alternativos y de error
- **E1, warning propio de Tunner:** aparece fuera de la región silenciada y debe corregirse en su propio contexto.
- **E2, compilador MSVC:** no se aplican pragmas GCC; se conserva `/W4`.
- **E3, otro warning de proveedor:** permanece visible hasta su análisis; no se amplía la lista automáticamente.
- **E4, build falla:** CMake entrega el diagnóstico y CI marca fallo.

## Postcondiciones
- Las advertencias estrictas siguen activas para el código propio.
- No cambian ABI, salida sonora ni comportamiento de ejecución.
