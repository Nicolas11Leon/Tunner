# UC-261: importar y revisar notación OMR polifónica

## Actor
Músico que importa una partitura local y ajusta su reconocimiento.

## Diagrama de casos de uso
```mermaid
flowchart LR
  M[Músico] --> I((Importar partitura))
  M --> P((Elegir perfil OMR))
  M --> R((Revisar polifonía y sistemas))
  M --> C((Corregir detección))
  R --> S((Comparar salida original y corregida))
  P --> I
  I --> R
```

## Diagrama de secuencia
```mermaid
sequenceDiagram
  actor M as Músico
  participant UI as Importador
  participant Pref as Preferencias locales
  participant OMR as Motor OMR
  participant Rev as Sesión de revisión
  M->>UI: Selecciona archivo y perfil
  UI->>Pref: Cargar/guardar opciones saneadas
  UI->>OMR: Analizar copia de entrada con opciones
  OMR-->>UI: Eventos, staves y confianza explicable
  UI->>Rev: Crear sesión con salida original inmutable
  UI-->>M: Mostrar grupos, avisos y controles
  M->>Rev: Ajustar staff/voz/evento
  Rev-->>M: Mostrar diferencias con original
```

## Precondiciones
- Archivo de partitura disponible localmente y formato admitido por el importador.
- Preferencias válidas o perfil predeterminado disponible.

## Flujo principal
1. El músico elige un perfil o ajusta agrupación/umbral.
2. El motor detecta pentagramas y compases; agrupa únicamente con evidencia suficiente.
3. El modelo conserva eventos simultáneos, orden de staff, clave local y voces.
4. La UI señala detecciones débiles y permite revisar o corregirlas.
5. La comparación muestra diferencias sin modificar el archivo fuente ni la salida original.
6. El músico confirma la copia revisada para continuar.

## Flujos alternativos y de error
- **A1, evidencia insuficiente:** staves quedan separados, se explica la incertidumbre y se permite asociación manual.
- **A2, baja confianza:** el usuario confirma revisión, ajusta detección o continúa bajo su responsabilidad según preferencia.
- **E1, preferencias corruptas/fuera de rango:** se restablecen valores seguros y se informa diagnóstico.
- **E2, estructura no compatible:** no se combinan staves si ello perdería clave/armadura; se presenta el resultado separado.
- **E3, entrada inválida:** se informa el error sin mutar ni reemplazar el archivo original.

## Postcondiciones
- La partitura aceptada representa simultaneidad y conserva staff/voz y los metadatos detectados.
- Preferencias guardadas localmente; la entrada y el resultado original permanecen intactos.
