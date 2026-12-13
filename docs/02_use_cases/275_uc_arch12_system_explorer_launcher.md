# Caso de Uso UC-275: Abrir workspace en el explorador del sistema (ARCH-12)

- **ID:** `UC-275`
- **Actor primario:** Usuario del workspace
- **Objetivo:** Abrir en el explorador nativo una carpeta confinada al workspace actual.
- **Precondiciones:** Existe un repositorio de workspace y una implementación del puerto `ISystemExplorerLauncher` inyectada.
- **Postcondiciones:** El launcher recibe el directorio seguro solicitado o el repositorio devuelve `false` con advertencia.

## Diagrama de Casos de Uso

```mermaid
flowchart LR
  User[Usuario] --> UC1((Abrir ubicación en explorador del sistema))
  UC1 --> Repo[Repositorio local de workspace]
  Repo --> Guard[Resolución segura de ruta]
  Repo --> Port[ISystemExplorerLauncher]
  Port --> OS[Explorador del sistema]
  Test[Pruebas con fake] --> UC2((Verificar ruta y resultado sin procesos reales))
  UC2 --> Port
```

## Diagrama de Flujo / Secuencia

```mermaid
sequenceDiagram
  actor U as Usuario
  participant UI as UI de workspace
  participant R as LocalDiskStudioFileSystemRepository
  participant G as Validador de sandbox
  participant L as ISystemExplorerLauncher
  participant OS as Explorador del sistema
  U->>UI: Solicita abrir una ruta relativa
  UI->>R: openInSystemExplorer(ruta)
  R->>G: Resuelve y verifica contención
  G-->>R: Directorio absoluto seguro
  R->>L: launch(directoryPath)
  L->>OS: Inicia comando detached de plataforma
  OS-->>L: Inicio aceptado o error
  L-->>R: bool
  R-->>UI: true/false
```

## Flujo principal

1. El usuario selecciona abrir en el explorador una carpeta o archivo del workspace.
2. El repositorio resuelve la ruta relativa contra la raíz canónica y verifica contención.
3. Si se pidió un archivo, determina su carpeta padre; si la carpeta no existe, la crea dentro del workspace.
4. El repositorio entrega el directorio al puerto inyectado.
5. La implementación de infraestructura inicia el comando de plataforma y devuelve si pudo iniciarlo.

## Flujos alternativos / error

- **A1 — Ruta raíz:** el repositorio entrega la raíz canónica del workspace.
- **A2 — Launcher rechaza:** devuelve `false` y se registra una advertencia.
- **E1 — Ruta fuera del sandbox:** la validación impide delegar al launcher y devuelve `false` con advertencia.
- **E2 — Proceso no disponible/excepción:** la implementación devuelve `false`; no se informa éxito falso.
- **E3 — Plataforma no soportada:** la implementación devuelve `false` sin iniciar proceso.
