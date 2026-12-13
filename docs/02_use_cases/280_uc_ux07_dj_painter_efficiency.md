# UC-280: Renderizado eficiente de la consola DJ

## Actor y estado

- **Actor primario:** operador DJ.
- **Actores secundarios:** ViewModel de consola, painters DJ y compositor Flutter.
- **Precondiciones:** la consola DJ está visible y el ViewModel provee snapshot de estado.
- **Postcondiciones:** los canvas muestran el estado actual, solo se repintan cuando cambian entradas visuales y layouts repetidos se reutilizan dentro de un cache con vida acotada.

## Diagrama de casos de uso

```mermaid
flowchart LR
    U[Operador DJ] --> C((Usar consola DJ))
    C --> V[Actualizar estado visible]
    C --> R((Renderizar canvas))
    R --> S[Comparar snapshot en shouldRepaint]
    R --> T[Reutilizar layout TextPainter]
    T --> L[Cache LRU por widget]
    L --> D[Eviction y disposal deterministas]
    R --> B[Aislar repaint por canvas]
```

## Flujo principal

1. El ViewModel emite un cambio de control o telemetría y reconstruye el delegate correspondiente.
2. Hardware crea un snapshot inmutable de valores de zona; waveform/jog pasan sus entradas visuales actuales.
3. `shouldRepaint` compara entradas nuevas y anteriores y omite el trabajo si son equivalentes.
4. Si se necesita pintar, cada painter solicita layouts al cache de su widget.
5. En un hit, el `TextPainter` ya maquetado se pinta; en un miss se crea, maqueta y guarda.
6. Si el cache llega a 64 entradas, dispone la clave menos reciente antes de insertar.
7. Flutter confina el repaint a los boundaries pro/split o existentes.
8. Al desmontar el widget, se dispone cada entrada que permanece en cache.

## Flujos alternativos y de error

- **A1: cambia fuente, estilo, color, texto o dirección:** se crea un layout nuevo; el anterior queda sujeto a eviction.
- **A2: estado visible no cambia:** `shouldRepaint` retorna `false`; no se invalida la display list.
- **A3: cache lleno:** se dispone la entrada LRU y el uso continúa con el nuevo texto.
- **E1: widget se desmonta:** cache cerrado; no admite nuevas consultas y todas las entradas se liberan.
- **E2: snapshot ausente:** se pinta sin valores de controles y la consola conserva su aspecto estático.

## Diagrama de secuencia

```mermaid
sequenceDiagram
    actor DJ as Operador DJ
    participant VM as DjConsoleViewModel
    participant W as DjCachedCustomPaint State
    participant P as CustomPainter
    participant C as DjTextLayoutCache
    participant F as Flutter compositor
    DJ->>VM: Cambiar control / avanzar reproducción
    VM-->>W: Reconstruir con estado visible
    W->>P: Crear delegate con snapshot y cache
    P->>P: shouldRepaint(old, new)
    alt Estado visual cambió
        P->>C: Obtener layout(texto, estilo, dirección)
        alt Cache hit
            C-->>P: TextPainter maquetado
        else Cache miss
            C->>C: Crear y layout; eviction si 64 entradas
            C-->>P: TextPainter maquetado
        end
        P->>F: Pintar dentro de RepaintBoundary
    else Estado sin cambios
        P-->>F: Omitir repaint
    end
    W->>C: dispose al desmontar
```
