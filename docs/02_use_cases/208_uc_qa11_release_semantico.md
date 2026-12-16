# UC-208: Generar release semántico al promover Tunner

## Metadatos del Caso de Uso

- **ID del Caso de Uso:** `UC-208-SEMANTIC-RELEASE-PROMOTION`
- **Nombre Canónico:** Generar un release semántico al promover `qa` a `main`
- **Fase Asociada:** Fase 4
- **Actor Principal:** Mantenedor de Tunner
- **Actores Secundarios:** GitHub Actions, GitHub Releases
- **Estado:** Review

## 1. Descripción Breve y Propósito

El mantenedor promueve `qa` a `main`; Tunner asigna una versión semántica, genera notas y construye los artefactos de esa versión desde el commit fusionado.

## 2. Diagrama de Caso de Uso

```mermaid
flowchart LR
    Mantenedor((Mantenedor))
    subgraph GitHub["GitHub / Tunner"]
        Promote([Fusionar promoción qa → main])
        Bump([Calcular versión SemVer])
        Notes([Generar notas desde tag anterior])
        Build([Compilar artefactos multiplataforma])
        Publish([Publicar GitHub Release])
    end
    Mantenedor --> Promote --> Bump --> Notes --> Build --> Publish
```

## 3. Precondiciones y Postcondiciones

### 3.1 Precondiciones

1. Existe un PR desde la rama `qa` del repositorio hacia `main`.
2. Un mantenedor fusiona el PR.
3. Los permisos de Actions permiten crear tags/releases.

### 3.2 Postcondiciones

1. El release semántico refiere al SHA fusionado.
2. El release contiene notas generadas y los artefactos que completaron sus builds.
3. Los reintentos no incrementan de nuevo la versión del mismo SHA.

## 4. Diagrama de Flujo y Secuencia

```mermaid
sequenceDiagram
    autonumber
    actor M as Mantenedor
    participant PR as Pull Request qa → main
    participant A as GitHub Actions
    participant R as GitHub Releases
    participant B as Workflow multiplataforma
    M->>PR: Fusiona promoción
    PR-->>A: Evento closed con merged=true
    A->>A: Validar rama y leer etiquetas semver
    A->>A: Calcular siguiente tag (patch por defecto)
    A->>R: Crear tag/release con notas generadas
    A->>B: Ejecutar builds para el tag calculado
    B-->>R: Adjuntar artefactos y publicar
    R-->>M: Release semántico disponible
```

## 5. Flujo Principal

1. El mantenedor fusiona un PR de `qa` a `main`.
2. El workflow lee la última versión estable y las etiquetas SemVer del PR.
3. Calcula `major`, `minor` o `patch`; usa `patch` si no se indicó ninguna.
4. Crea el release con notas desde el tag anterior.
5. Ejecuta builds multiplataforma desde el tag y publica al concluir los jobs requeridos.

## 6. Flujos Alternativos y Excepciones

- **A1: etiqueta ausente.** Se incrementa `patch`.
- **E1: etiquetas incompatibles.** El workflow falla antes de crear release.
- **E2: PR no fusionado o rama origen distinta.** No se crea release.
- **E3: build requerido falla.** La publicación no avanza.
- **E4: reintento del mismo SHA.** Se reutiliza el tag estable ya asociado a ese SHA.

## 7. Criterios de Calidad

- Permisos mínimos de GitHub Actions.
- El tag, release y artefactos refieren al mismo SHA.
- La automatización no modifica el runtime offline-first de Tunner.
