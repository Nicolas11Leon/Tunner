# Expediente 1549: que CI avise cuando un archivo nuevo no se usa

## Metadatos del Expediente

- **Issue:** [#1549](https://github.com/Nicolas11Leon/Tunner/issues/1549) (EST-004)
- **Épica, fase y carril:** [EST-E01 (#1536)](https://github.com/Nicolas11Leon/Tunner/issues/1536) · EST Fase 0 · Carril Plataforma
- **Tipo:** Historia
- **Estado:** Pruebas
- **PR:** [#1646](https://github.com/Nicolas11Leon/Tunner/pull/1646)
- **ADR y casos de uso relacionados:** [ADR 0368](../../04_adrs/0368_todo_archivo_nuevo_se_usa.md). No hay caso de uso: es una comprobación del repositorio, no una función de la app.

---

## 1. Plan

- **Qué problema tiene el usuario:** hay funciones terminadas y probadas que no se pueden abrir desde ninguna pantalla. El 18 de diciembre se cerraron 50 issues con todo su código en ese estado, y CI estaba en verde.
- **Qué cambiará:** una prueba sigue las importaciones desde la app y desde el MCP. Si un archivo de `lib/` no se alcanza, falla y lo nombra. Los casos de hoy quedan en una lista que solo puede reducirse.
- **Qué no se va a tocar:** ninguno de los archivos sin usar. Qué se conecta y qué se borra lo decide [EST-035](https://github.com/Nicolas11Leon/Tunner/issues/1580). Tampoco cambian los trabajos de CI ni sus nombres.
- **Hecho cuando:**
  - un PR que añade un archivo al que no se llega desde la app ni desde el MCP queda en rojo, y el mensaje lo nombra;
  - los casos actuales quedan en una lista que solo puede reducirse.

## 2. Análisis

### Estado actual y causa

Las importaciones seguidas desde `lib/main.dart` y `bin/tunner_mcp_server.dart` llegan a 993 de los 1.101 archivos de `lib/`. Quedan 108 fuera, con 13.171 líneas:

| Módulo | Archivos | Módulo | Archivos |
|---|---|---|---|
| `features/sheet_music` | 17 | `features/tuner` | 6 |
| `features/modular_rack` | 15 | `core/drag_drop` | 3 |
| `core/design_system` | 12 | `core/packaging` | 2 |
| `features/dj_console` | 8 | `features/score_editor` | 2 |
| `features/instrument` | 8 | `features/song_library` | 2 |
| `features/media_vault` | 8 | Otros doce módulos, uno cada uno | 12 |
| `features/pedagogy` | 7 | | |
| `features/audio_synthesizer` | 6 | | |

103 de los 108 tienen pruebas. Por eso nadie lo nota: la prueba importa el archivo directamente, la cobertura sube y CI queda en verde.

**Diferencia con las cifras anteriores.** El issue dice 107 porque contaba también lo que usa `tool/`. El archivo de diferencia es `features/song_library/data/alexandria_library_file_exporter.dart`, que solo usa el programa que genera la biblioteca de canciones. La auditoría habla de 70 piezas porque contó funciones terminadas, no archivos auxiliares.

- **Piezas ya escritas que se pueden aprovechar:** `test/core/architecture/import_graph/import_graph_analyzer.dart` ya lee las importaciones de todo `lib/`, también las condicionales, las que ocupan varias líneas y `part`. Solo falta recorrerlas desde los puntos de entrada.
- **Drivers:**
  - Un issue no está hecho si nadie puede usar lo que construyó.
  - Proteger `qa` ([EST-005](https://github.com/Nicolas11Leon/Tunner/issues/1550)) espera a esta comprobación.
  - [EST-035](https://github.com/Nicolas11Leon/Tunner/issues/1580) necesita una lista que no crezca mientras se vacía.
- **Killers:**
  - *Que alguien añada su archivo a la lista para que la prueba pase.* Señal: la lista crece. Respuesta: en CI se compara con la de la rama de destino.
  - *Que la comparación deje de hacerse sin que nadie lo note.* Señal: el flujo de CI pierde la variable o el segundo commit. Respuesta: otra prueba comprueba las dos cosas, y si la rama de destino no se puede leer, la comparación falla en vez de darse por buena.
  - *Que la prueba señale un archivo que sí se usa.* Señal: aparece en rojo un archivo conectado. Respuesta: en una importación condicional cuentan todas las ramas. En `lib/` y `bin/` no hay código marcado con `vm:entry-point`, que sería la otra forma de llegar sin importar.
  - *Que choque con los PR abiertos.* Señal: conflicto en `ci.yml`. Respuesta: el [PR 1641](https://github.com/Nicolas11Leon/Tunner/pull/1641) y el [PR 1642](https://github.com/Nicolas11Leon/Tunner/pull/1642) cambian otras partes del archivo. Con los seis PR abiertos aplicados, la lista es la misma.

**Cómo se conoce la rama de destino.** GitHub prueba cada PR sobre un commit de fusión. Se comprobó con los PR 1641 y 1645: el primer padre de ese commit es la punta que tenía `qa` al actualizarse el PR. Al fusionar en `qa`, el primer padre es la punta anterior. En los dos casos basta con descargar dos commits en lugar de uno y leer la lista de `HEAD^1`.

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| Prueba con una lista que solo se reduce | Frena los casos nuevos desde hoy | Una lista que hay que vaciar | Elegida |
| Un número máximo | Más corto | Deja cambiar un archivo por otro y no dice cuál | Descartada |
| Un guion aparte en CI | Separado de las pruebas | Quien contribuye no lo ve en su equipo | Descartada |
| Descargar la rama de destino desde la prueba | No se toca `ci.yml` | Una prueba que depende de la red | Descartada |

El resto de alternativas está en el [ADR 0368](../../04_adrs/0368_todo_archivo_nuevo_se_usa.md).

## 3. Diagramas

Qué decide la prueba para cada archivo:

```mermaid
flowchart TD
    A["Archivo de lib/"] --> B{"¿Se llega desde la app<br/>o desde el MCP?"}
    B -- sí --> C{"¿Está en la lista?"}
    C -- no --> V["Correcto"]
    C -- sí --> R1["Rojo: quítalo de la lista"]
    B -- no --> D{"¿Está en la lista?"}
    D -- no --> R2["Rojo: conéctalo o bórralo"]
    D -- sí --> V
```

Qué ocurre en un PR:

```mermaid
sequenceDiagram
    actor P as Quien contribuye
    participant G as GitHub Actions
    participant T as Prueba
    participant R as Repositorio
    P->>G: abre o actualiza el PR
    G->>R: descarga el commit de fusión y sus padres
    G->>T: ejecuta las pruebas con UNUSED_CODE_BASE_REF=HEAD^1
    T->>R: lee las importaciones de lib/ y bin/
    T->>R: lee la lista de HEAD^1
    alt hay un archivo sin usar que no está en la lista
        T-->>P: rojo, con su nombre y qué hacer
    else la lista tiene un archivo más que la de destino
        T-->>P: rojo, con su nombre
    else un archivo de la lista ya se usa o ya no existe
        T-->>P: rojo, pide quitarlo de la lista
    else nada de lo anterior
        T-->>P: verde
    end
```

## 4. Implementación

- **Qué se cambió y dónde:**
  - `unused_code_checker.dart` (nuevo): busca los archivos que no se alcanzan, lee la lista y redacta los mensajes.
  - `unused_code_list.txt` (nuevo): los 108 archivos de hoy, en orden.
  - `unused_code_test.dart` (nuevo): nueve pruebas, de la A a la I.
  - `ci.yml`, solo en `test-shard`: descarga dos commits y pasa `UNUSED_CODE_BASE_REF: HEAD^1`.
  - `CONTRIBUTING.md` y la tesis de arquitectura: una línea con la regla en cada uno.
- **Qué fue distinto al plan, y por qué:** el plan no contaba con los ganchos de Git. Quien ejecute las pruebas desde uno hereda variables como `GIT_DIR`, que señalan su repositorio y mandan más que la carpeta de trabajo. La comprobación las quita antes de llamar a Git.
- **Constantes nuevas y su justificación:** ninguna.
- **Cómo volver atrás si falla:** revertir el commit. No cambia nada de `lib/`.

## 5. Pruebas

La comprobación no existía, así que no hay un «antes» con el que comparar. En su lugar se provocó cada fallo y se miró qué decía. Los archivos están en `test/core/architecture/unused_code/`.

| Prueba | Antes del cambio | Después del cambio | Dónde está |
|---|---|---|---|
| Un archivo nuevo sin conectar | CI en verde | Rojo, con su ruta y «Conéctalos desde la app o el MCP, o bórralos» | B y G, y a mano |
| El mismo archivo, añadido a la lista | CI en verde | Rojo: «La lista solo puede reducirse», con su ruta | D y G, y a mano |
| Se quita de la lista un archivo que sigue sin usarse | No había lista | Rojo, con su ruta | G, y a mano |
| Un archivo de la lista ya se usa o ya no existe | No había lista | Rojo: pide quitarlo | C, y a mano |
| La rama de destino no se puede leer | No se leía | Rojo: dice que faltan commits por descargar | E, y a mano |
| Situación de CI: commit de fusión y dos commits descargados | No se comparaba | Se compara con la lista de destino | A mano |
| Lo mismo con un solo commit descargado | No se comparaba | Rojo, con el error anterior | A mano |
| `ci.yml` sin los dos commits o sin la variable | CI en verde | Rojo | I |
| Cadenas de importaciones, `export`, `part`, condicionales y ciclos | No se miraban | Cada archivo se cuenta bien | A |
| Desde un gancho de Git, con `GIT_DIR` de otro repositorio | Los mismos comandos sin el arreglo escriben un commit en ese repositorio y borran sus archivos | Pasa, y el otro repositorio no cambia | E, y a mano |

- **Resultado:** `test/core/architecture` y `test/core/ci`, 68 pasan. `flutter analyze --fatal-infos` no da avisos y el formato no cambia nada.
- **Comprobado en la app:** no aplica. La app no cambia.
- **Comprobado al oído:** no aplica.
- **Lo que no se probó:** la CI de GitHub, que se verá en el PR.

## 6. Arreglos

Fallo que encontró la auditoría, antes de abrir el PR:

| Fecha | Fallo | Causa | Arreglo | Prueba que evita que vuelva |
|---|---|---|---|---|
| 2026-12-29 | Desde un gancho de Git, la prueba E podía escribir su commit de ejemplo en el repositorio de quien la ejecuta | Heredaba `GIT_DIR` | Se quitan las variables `GIT_*` | E, ejecutada a mano con `GIT_DIR` puesto |

## 7. Cierre

- [x] Se cumplen todos los puntos de «Hecho cuando».
- [ ] CI está en verde.
- [ ] Una persona lo usó en la app: no aplica.
- [ ] Los textos nuevos están en español e inglés: no aplica. Solo los lee quien desarrolla.
- [x] No queda ninguna pieza terminada sin conectar.
- [x] Los documentos relacionados están actualizados.
