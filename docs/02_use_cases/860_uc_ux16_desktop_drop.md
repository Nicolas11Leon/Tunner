# Caso de uso 860: Entrada de archivos de escritorio

```mermaid
flowchart LR
  U([Músico]) --> D[Arrastrar archivo]
  D --> V[Validar tipo y tamaño]
  V --> O[Abrir en el estudio]
```

```mermaid
sequenceDiagram
  actor U as Músico
  participant W as Ventana
  participant A as Adaptador
  participant C as Controlador
  U->>W: Soltar archivo
  W->>A: Solicitar lectura
  alt Tipo y tamaño admitidos
    A-->>W: Entidad con contenido
    W->>C: Abrir archivo
  else Entrada inválida
    A-->>W: Rechazo
    W-->>U: Mostrar aviso
  end
```

## Precondiciones
Ventana de escritorio abierta y archivo accesible.

## Postcondiciones
El contenido válido se abre mediante las acciones existentes.

## Flujo principal
Soltar el archivo, validar, leer y abrir en el estudio.

## Flujos alternativos y de error
Tipo desconocido, archivo ilegible o tamaño excedido: informar sin abrir. Los archivos de un grupo se procesan individualmente.
