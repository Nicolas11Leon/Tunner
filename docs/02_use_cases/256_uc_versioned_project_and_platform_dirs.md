# Caso de Uso 256: Gestión de Versiones de Proyecto y Directorios de Plataforma (A2-US-8.5)

- **ID del Caso de Uso:** `UC-256`
- **Título Oficial:** Formato de Proyecto Versionado y Directorios de Plataforma Correctos
- **Estado:** Aprobado
- **Fase Asociada:** Fase 2 (A2-US-8.5)

## 1. Resumen
Este caso de uso describe el flujo de migración explícita de esquemas de proyectos (`schemaVersion` v1 a v2), la resolución estricta de directorios de soporte en plataforma sin fallbacks silenciosos a `/tmp`, la ejecución con timeout y validación de rutas de `ffmpeg`, y la verificación criptográfica SHA-256 de integridad de paquetes sin ocultar fallos.

## 2. Diagrama de Casos de Uso (Mermaid)
```mermaid
flowchart TD
    User["Productor / Usuario"] --> LoadProject["Cargar Archivo .tunner"]
    LoadProject --> CheckSchema["Verificar schemaVersion"]
    CheckSchema -->|v1| MigrateV2["Migrar a v2 (PPQ 960) + Backup .bak"]
    CheckSchema -->|v2| LoadDirect["Cargar Directamente"]
    MigrateV2 --> VerifyIntegrity["Verificar SHA-256 Hash en Manifest"]
    LoadDirect --> VerifyIntegrity
    VerifyIntegrity -->|Valido| Success["Sesión de Estudio Activa"]
    VerifyIntegrity -->|Corrupto| Exception["Lanzar TunnerPackageCorruptedException"]
```

## 3. Diagrama de Secuencia (Mermaid)
```mermaid
sequenceDiagram
    participant UI as Presentation
    participant Migrator as TunnerProjectFileMigrator
    participant Codec as TunnerPackageCodecService
    participant Storage as Platform Storage

    UI->>Migrator: migrateFile(filePath)
    Migrator->>Storage: Leer bytes originales
    Migrator->>Codec: Validar Magic Bytes (TUNP / PK)
    alt schemaVersion < 2
        Migrator->>Migrator: migratePackage() [v1 -> v2]
        Migrator->>Storage: Escribir Backup (.bak) atómico
        Migrator->>Storage: Escribir Archivo Migrado atómico
    end
    UI->>Codec: decodePackage(bytes, verifyHashes: true)
    Codec->>Codec: Verificar SHA-256 fileHashes
    alt Hash mismatch
        Codec-->>UI: TunnerPackageCorruptedException
    else Hash valid
        Codec-->>UI: TunnerProjectPackageEntity
    end
```
