# UC-862 — Grabar con retorno calibrado

## Actor
Músico

## Precondiciones
Existe acompañamiento en la línea de tiempo. El usuario seleccionó entrada y salida y puede conectar físicamente ambas para calibrar.

## Casos de uso
```mermaid
flowchart LR
  M[Músico] --> C((Calibrar ruta))
  M --> G((Grabar toma))
  G --> V((Validar perfil))
```

## Secuencia
```mermaid
sequenceDiagram
  actor M as Músico
  participant V as Bóveda
  participant A as Audio
  participant P as Perfiles
  M->>V: Calibrar
  V->>A: Capturar y reproducir referencia
  A-->>V: Retorno PCM
  V->>P: Guardar retardo válido
  M->>V: Grabar
  V->>P: Consultar ruta
  V->>A: Capturar y reproducir acompañamiento
  M->>V: Detener
  V->>V: Recortar y colocar toma
```

## Flujo principal y postcondiciones
El músico calibra, inicia la toma y la detiene. La Bóveda guarda un activo de grabación y un clip alineado en una pista nueva.

## Flujos alternativos y errores
Sin retorno fiable o con ruta distinta se solicita calibrar. Al cancelar se liberan los recursos y no se publica una toma incompleta.
