# Caso de Uso 254: Atomización de God Classes Restantes (ARCH-10)

- **ID:** `UC-254`
- **Historia:** `A2-US-8.4 (#377) [S2]`
- **Módulo:** Arquitectura / Shell / Workspaces / DJ Console / MCP
- **Estado:** En Progreso

---

## 1. Diagrama de Casos de Uso

```mermaid
flowchart LR
    Dev["Ingeniero / Agente IA"]
    CI["CI / Architecture Test Suite"]

    subgraph Sistema["Tunner Monolith (ARCH-10)"]
        UC1(("UC-254.1: Atomizar Módulos MCP\n(Fachada <= 300 LOC + Submódulos <= 700 LOC)"))
        UC2(("UC-254.2: Atomizar Shells y Workspaces\n(Widgets y Controllers <= 700 LOC)"))
        UC3(("UC-254.3: Atomizar DJ Console y ViewModel\n(Delegados y Paneles <= 700 LOC)"))
        UC4(("UC-254.4: Verificar Límite <= 700 LOC\ny Regresión Funcional"))
    end

    Dev --> UC1
    Dev --> UC2
    Dev --> UC3
    CI --> UC4
    UC1 -.->|incluye| UC4
    UC2 -.->|incluye| UC4
    UC3 -.->|incluye| UC4
```

---

## 2. Diagrama de Flujo / Secuencia de Atomización

```mermaid
sequenceDiagram
    participant Test as "a2_us_8_4_god_classes_loc_test.dart"
    participant Facade as "Módulo MCP / Shell / ViewModel"
    participant Sub as "Submódulos / Controllers / Widgets"
    participant Analyzer as "flutter analyze & flutter test"

    Test->>Facade: Verifica LOC <= 700 (falla antes del refactor)
    Facade->>Sub: Extrae grupos cohesivos de herramientas / UI / estado
    Note over Facade,Sub: Preserva 100% APIs públicas, Key(...) y nombres de tools MCP
    Facade->>Sub: Delega registro MCP o composición de UI/estado
    Test->>Facade: Verifica LOC <= 700 en archivo raíz y submódulos
    Test->>Sub: Verifica LOC <= 700 en cada archivo extraído
    Analyzer->>Facade: Ejecuta análisis estático y suite de pruebas
    Analyzer-->>Test: 0 issues, 100% pruebas pasando
```

---

## 3. Especificación del Caso de Uso

### Precondiciones
1. Existen archivos en `lib/features/navigation/`, `lib/features/workspaces/`, `lib/core/design_system/organisms/`, `lib/features/dj_console/` y `lib/mcp/modules/` que superan las 700 líneas de código (LOC).
2. La suite de pruebas existente (`test/mcp/`, `test/features/navigation/`, `test/features/workspaces/`, `test/features/dj_console/`, `test/core/architecture/`) pasa en la línea base.

### Postcondiciones
1. Todos los archivos objetivo y todos los archivos en `lib/mcp/modules/**/*.dart` tienen `<= 700` LOC.
2. Cada módulo MCP actúa como fachada (`<= 300` LOC idealmente, siempre `<= 700` LOC) delegando a submódulos cohesivos por caso de uso en `lib/mcp/modules/<module>/`.
3. Todas las APIs públicas, nombres de herramientas MCP, esquemas JSON y `Key(...)` de widgets se preservan al 100%.
4. `flutter analyze --no-pub` reporta `No issues found!` y todas las pruebas de arquitectura y features pasan.

### Flujo Principal
1. Se crea el test de arquitectura `test/core/architecture/a2_us_8_4_god_classes_loc_test.dart` para auditar el límite de 700 LOC.
2. Se atomizan los 17 módulos MCP en `lib/mcp/modules/` agrupando herramientas por caso de uso en submódulos privados o helpers dentro de `lib/mcp/modules/<module>/`.
3. Se atomizan `studio_desktop_app_shell.dart`, `main_app_shell.dart`, `composition_notation_workspace_view.dart`, `dj_console_view_model.dart` y `dj_studio_workstation_view.dart` extrayendo sub-widgets, barras, paneles y controladores/delegados cohesivos.
4. Se formatea únicamente el código modificado/creado y se ejecutan `flutter analyze --no-pub` y las suites `flutter test --no-pub`.

### Flujos Alternativos y de Error
- **FA-1 (Dependencia circular entre submódulos):** Si dos submódulos comparten helpers de validación o serialización, se extrae un archivo `*_shared.dart` o `*_helpers.dart` dentro del mismo directorio de módulo/feature.
- **FE-1 (Ruptura de `Key(...)` o API pública en tests):** Si un test falla por no encontrar un widget o método público, se restaura la delegación o `Key` en la fachada sin reintroducir lógica pesada.
- **FE-2 (Exceso de LOC en submódulo extraído):** Si un submódulo supera 700 LOC, se subdivide nuevamente por sub-caso de uso antes de finalizar.
