# UC-276: Construir y copiar snapshots musicales inmutables

**Actor:** Importador o consumidor de una partitura. **Precondiciones:** datos de un score o paquete musical disponibles. **Postcondiciones:** la entidad conserva un snapshot estable y cualquier mutación posterior de las colecciones fuente no altera sus datos.

## Diagrama de casos de uso

```mermaid
flowchart LR
    I[Importador o consumidor] --> B((Construir paquete musical))
    I --> C((Copiar score o paquete))
    B --> S[Snapshot inmutable]
    C --> S
    S --> J[Serialización estable]
```

## Precondiciones y postcondiciones

- **Precondiciones:** el llamador entrega colecciones válidas de stems, partes, medidas o símbolos.
- **Postcondiciones:** el agregado conserva los valores recibidos al construirlo; las colecciones públicas no aceptan escrituras; el JSON sigue representando los mismos valores.

## Flujo principal

1. El importador crea listas y mapas mutables a partir del parser.
2. El constructor de `SongPackage`/`HierarchicalScore` realiza snapshots no modificables.
3. Los constructores de medida, signatura y acorde congelan sus colecciones propias.
4. El consumidor lee y serializa la entidad sin obtener acceso mutable a su estado.
5. `copyWith` construye otro snapshot a partir de los cambios solicitados.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    actor I as Importador/consumidor
    participant M as Modelos de dominio
    participant C as Colecciones fuente
    I->>M: construir score y paquete
    M->>C: copiar listas/mapas
    M-->>I: entidades con colecciones no modificables
    I->>C: mutar entradas retenidas
    Note over M: El snapshot permanece igual
    I->>M: copyWith(nuevos valores)
    M-->>I: nueva entidad aislada
    I->>M: toMap()
    M-->>I: serialización compatible
```

## Flujos alternativos y errores

- **Colección fuente cambia después:** la entidad mantiene el estado tomado en la construcción.
- **Mutación directa de una colección expuesta:** Dart lanza `UnsupportedError`; no se modifica el objeto.
- **Entrada desde `fromMap`:** el parser crea entidades y snapshots; el mapa original puede seguir cambiando sin afectar el resultado.
- **`copyWith` sin colección nueva:** conserva los valores existentes y retorna un agregado cuya API sigue siendo no modificable.
- **Datos de entrada con forma inválida:** se mantiene el comportamiento de validación y fallback existente; esta función no cambia la recuperación del parser.
