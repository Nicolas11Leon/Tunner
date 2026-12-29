# ADR-0368: Todo archivo nuevo se usa en la app o en el MCP

- **Estado:** Propuesto
- **Fecha:** 2026-12-29
- **Decisor:** Nicolás León
- **Issue y expediente:** [#1549](https://github.com/Nicolas11Leon/Tunner/issues/1549) · [Expediente 1549](../08_expedientes/EST-E01/1549_todo_archivo_nuevo_se_usa.md)
- **Relacionado:** se apoya en el analizador de importaciones de las pruebas de arquitectura (`test/core/architecture/import_graph/`)

---

## 1. Contexto

108 de los 1.101 archivos de `lib/` no se alcanzan ni desde la app ni desde el MCP. Suman 13.171 líneas. 103 tienen pruebas y CI queda en verde, pero nadie los puede usar.

El 18 de diciembre se cerraron 50 issues con todo su código en ese grupo. Ninguna comprobación lo avisó.

### Drivers

| Driver | Por qué pesa en la decisión |
|---|---|
| Una función que no se puede abrir no existe para quien usa la app | Un issue no puede darse por hecho si su código no se usa |
| Quien contribuye necesita saber qué hacer | El mensaje tiene que nombrar el archivo y dar la salida |
| Hay 108 casos anteriores | No se pueden resolver de golpe, pero no pueden aumentar |

---

## 2. Decisión

1. **Un archivo de `lib/` se usa si se llega a él desde `lib/main.dart` o desde los programas de `bin/`,** siguiendo `import`, `export` y `part`. En una importación condicional cuentan todas las ramas.
2. **Una prueba falla si aparece un archivo que no se usa.** Lo nombra y dice qué hacer: conectarlo, borrarlo o llevarlo a `test/` si solo lo usan las pruebas.
3. **Los 108 casos actuales están en una lista** (`test/core/architecture/unused_code/unused_code_list.txt`), y la lista solo se reduce:
   - si un archivo de la lista empieza a usarse o se borra, la prueba falla hasta que se quita de ella;
   - en CI, la prueba compara la lista con la de la rama de destino y falla si tiene algún archivo más. GitHub prueba cada PR sobre un commit de fusión, y el primer padre de ese commit es la rama de destino: basta con descargar dos commits (`fetch-depth: 2`) y leer la lista de `HEAD^1`.
4. **Usarse solo desde `tool/` no basta.** Esos programas no llegan a quien instala la app.

```mermaid
flowchart TD
    A["Archivo de lib/"] --> B{"¿Se llega desde la app<br/>o desde el MCP?"}
    B -- sí --> C{"¿Está en la lista?"}
    C -- no --> V["Correcto"]
    C -- sí --> R1["Rojo: quítalo de la lista"]
    B -- no --> D{"¿Está en la lista?"}
    D -- no --> R2["Rojo: conéctalo o bórralo"]
    D -- sí --> E{"¿Estaba ya en la lista<br/>de la rama de destino?"}
    E -- sí --> V
    E -- no --> R3["Rojo: la lista no puede crecer"]
```

---

## 3. Alternativas y trade-offs

| Alternativa | A favor | En contra | Resultado |
|---|---|---|---|
| **Prueba con una lista que solo se reduce** | Frena los casos nuevos desde hoy y no obliga a resolver los antiguos | Una lista que hay que vaciar | Elegida |
| Resolver primero los 108 y no tener lista | La regla queda limpia | Es el trabajo de [EST-035](https://github.com/Nicolas11Leon/Tunner/issues/1580). Mientras tanto seguirían entrando casos | Descartada |
| Un número máximo en vez de una lista | Más corto | Deja cambiar un archivo sin usar por otro y no dice cuál | Descartada |
| Un guion aparte en CI, como el del límite de 700 líneas | Separado de las pruebas | Quien contribuye no lo ve al ejecutar las pruebas | Descartada |
| Contar también lo que usa `tool/` | Un archivo menos en la lista | Daría por usado código que no llega a nadie | Descartada |
| Descargar la rama de destino desde la propia prueba | No se toca el flujo de CI | Una prueba que depende de la red | Descartada |

---

## 4. Consecuencias

**Mejora**

- Un issue ya no puede cerrarse con código que nadie puede abrir, salvo que la revisión lo acepte a sabiendas.
- La lista mide cuánto queda por conectar.

**Coste**

- Un trabajo grande no puede entrar por partes sin conectar. La primera parte tiene que verse en la app, aunque sea poco.
- Mover de sitio un archivo que no se usa obliga antes a conectarlo o a borrarlo.
- La regla mira archivos, no funciones: no ve un método sin usar dentro de un archivo que sí se usa.
