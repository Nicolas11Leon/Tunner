# Caso de Uso 132: Persistencia de Preferencias Avanzadas de DJ Console, SoundFont y Metrónomo

- **ID del Caso de Uso:** `UC-132`
- **Título:** Persistencia y Restauración de Configuración de DJ, SoundFont y Metrónomo
- **Actor Principal:** Usuario (Músico / DJ / Estudiante de Conservatorio) / Sistema Local
- **Precondiciones:** La aplicación Tunner está instalada y el servicio de almacenamiento local de preferencias está inicializado.

---

## 1. Diagrama de Casos de Uso (Mermaid)

```mermaid
graph TD
    User["Usuario / DJ"] -->|Modifica Ajustes| SettingsUI["Panel de Ajustes y Workstation"]
    SettingsUI -->|Actualiza ViewModel| Domain["AppUserSettingsEntity"]
    Domain -->|Serializa JSON| Storage["Almacenamiento Local (Local Persistence)"]
    Storage -->|Restaura en Arranque| Domain
```

---

## 2. Diagrama de Flujo / Secuencia (Mermaid)

```mermaid
sequenceDiagram
    participant U as Usuario
    participant V as AppUserSettingsEntity
    participant S as LocalStorage
    U->>V: Cambia crossfaderCurve, pitchRange, soundFontPath, metronomeTimbre
    V->>S: toMap() -> JSON serializado
    Note over S: Almacenamiento persistente en disco (offline-first)
    S->>V: fromMap(jsonMap) al iniciar la aplicación
    V-->>U: Restaura estado exacto sin pérdida de configuración
```

---

## 3. Flujo Principal (Main Flow)
1. El usuario modifica preferencias avanzadas en la estación de trabajo DJ, selector SoundFont o metrónomo.
2. La aplicación actualiza `AppUserSettingsEntity`.
3. El sistema invoca `toMap()` y persiste el JSON en almacenamiento local.
4. Al reiniciar la aplicación, `fromMap()` procesa el JSON validando rangos y tipos, restaurando íntegramente las preferencias.

---

## 4. Flujos Alternativos / de Error (Alternative / Exception Flows)
- **A1. Datos Corruptos o Fuera de Rango:** El método `fromMap()` detecta valores anómalos, registra el evento de corrupción y aplica automáticamente los valores por defecto seguros sin interrumpir el arranque de la aplicación.
