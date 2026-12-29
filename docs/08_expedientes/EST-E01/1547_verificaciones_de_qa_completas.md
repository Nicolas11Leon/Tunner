# Expediente 1547: que cada fusión en `qa` termine su verificación

## Metadatos del Expediente

- **Issue:** [#1547](https://github.com/Nicolas11Leon/Tunner/issues/1547) (EST-002)
- **Épica, fase y carril:** [EST-E01 (#1536)](https://github.com/Nicolas11Leon/Tunner/issues/1536) · EST Fase 0 · Carril Plataforma
- **Tipo:** Fallo
- **Estado:** Pruebas
- **PR:** [#1642](https://github.com/Nicolas11Leon/Tunner/pull/1642)
- **ADR y casos de uso relacionados:** [ADR 0217](../../04_adrs/0217_ci_linux_only_runners.md) (trabajos de CI). No hay ADR nuevo: no cambia qué se comprueba, solo que termine.

---

## 1. Plan

- **Qué problema tiene el usuario:** después de fusionar no se sabe si `qa` funciona. La verificación de cada fusión se cancela en cuanto entra la siguiente.
- **Qué cambiará:** cada fusión en `qa` o en `main` tendrá su propia verificación y llegará hasta el final. En los PR se seguirá cancelando la ejecución antigua al subir un cambio nuevo.
- **Qué no se va a tocar:** qué trabajos se ejecutan ni cuándo se lanzan. La publicación de versiones y la de la web (`semantic_release.yml` y `deploy_landing.yml`) ya no cancelan y se quedan como están.
- **Hecho cuando:**
  - dos fusiones seguidas en `qa` terminan con dos ejecuciones completas;
  - en los PR se siguen cancelando las ejecuciones antiguas.

## 2. Análisis

### Estado actual y causa

`.github/workflows/ci.yml:20-22` agrupa las ejecuciones por flujo, evento y rama, y cancela la que está en marcha cuando llega otra del mismo grupo:

```yaml
concurrency:
  group: ${{ github.workflow }}-${{ github.event_name }}-${{ github.ref }}
  cancel-in-progress: true
```

En un PR eso ahorra trabajo inútil: solo importa el último cambio. En `qa` todas las fusiones comparten la misma rama, así que cada una cancela la anterior.

`.github/workflows/secret-scan.yml:12-14` tiene el mismo bloque y el mismo efecto.

| Flujo | Periodo | Ejecuciones en `qa` | Canceladas |
|---|---|---|---|
| `Tunner CI Pipeline` | 17 a 21 de diciembre de 2026 | 132 | 119 |
| `Secret scan` | últimas 31 | 31 | 13 |

Quitar la cancelación no basta. Por defecto, GitHub admite una ejecución en marcha y una en espera por grupo ([documentación](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency)). Si llega una tercera, cancela la que esperaba, aunque `cancel-in-progress` sea `false`. Con tres fusiones seguidas se perdería la del medio. Cada fusión necesita su propio grupo.

- **Piezas ya escritas que se pueden aprovechar:** GitHub da un identificador único a cada ejecución, `github.run_id`, y su documentación lo propone como valor de reserva para el grupo.
- **Drivers:** proteger `qa` ([EST-005](https://github.com/Nicolas11Leon/Tunner/issues/1550)) y poder saber qué fusión la rompió.
- **Killers:**
  - *Que se acumulen ejecuciones.* Señal: las verificaciones de `qa` esperan en cola. Respuesta: el plan fija una fusión cada vez; no hay que hacer nada más mientras se cumpla.
  - *Que los PR dejen de cancelar.* Señal: dos ejecuciones del mismo PR en marcha a la vez. Respuesta: la prueba de contrato comprueba las dos mitades de la regla.

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| Grupo por PR y, fuera de los PR, uno por ejecución | Ninguna fusión se cancela ni espera | Más ejecuciones a la vez si se fusiona muy seguido | Elegida |
| Solo `cancel-in-progress: false` en `qa` | Un cambio menor | Con tres fusiones seguidas se cancela la que espera | Descartada |
| Poner las fusiones en cola (`queue: max`) | Ninguna se pierde y van en orden | El resultado de cada una espera a que acaben las anteriores, y GitHub no admite la cola junto a la cancelación que sí queremos en los PR | Descartada |
| Quitar el bloque entero | Lo más corto | En los PR se acumularían ejecuciones viejas | Descartada |
| Agrupar por el identificador del cambio (`github.sha`) | Grupo legible | Relanzar a mano el mismo cambio cancelaría la ejecución anterior | Descartada |

## 3. Diagramas

```mermaid
sequenceDiagram
    participant M as Mantenedor
    participant Q as qa
    participant G as GitHub Actions
    M->>Q: fusiona el PR 1
    Q->>G: ejecución 1, grupo propio
    M->>Q: fusiona el PR 2
    Q->>G: ejecución 2, grupo propio
    Note over G: antes, la ejecución 2 cancelaba la 1
    G-->>M: resultado del PR 1
    G-->>M: resultado del PR 2
```

```mermaid
flowchart TD
    E[Evento] --> P{¿Es un PR?}
    P -- sí --> A[Grupo: flujo y rama del PR. La nueva cancela a la antigua]
    P -- no: qa o main --> B[Grupo: flujo y número de ejecución. Nadie la cancela]
```

## 4. Implementación

- **Qué se cambió y dónde:**
  - `.github/workflows/ci.yml` y `.github/workflows/secret-scan.yml`: el bloque `concurrency`, con un comentario que explica por qué. Nada más cambia en ellos.

    ```yaml
    concurrency:
      group: ${{ github.workflow }}-${{ github.event_name == 'pull_request' && github.ref || github.run_id }}
      cancel-in-progress: ${{ github.event_name == 'pull_request' }}
    ```

  - `test/core/ci/est_002_qa_runs_not_cancelled_contract_test.dart` (nuevo): calcula en qué grupo cae cada ejecución y si cancela a otra, para una fusión en `qa`, una en `main` y un PR. Si alguien escribe en el bloque una expresión que la prueba no conoce, falla y dice cuál.
- **Qué fue distinto al plan, y por qué:** nada.
- **Constantes nuevas y su justificación:** no hay.
- **Cómo volver atrás si falla:** revertir el commit. No afecta a la app.

## 5. Pruebas

| Prueba, en los dos flujos | Antes del cambio | Después del cambio | Dónde está |
|---|---|---|---|
| Dos fusiones en `qa` tienen grupos distintos y no cancelan | Falla: comparten el grupo `Tunner CI Pipeline-push-refs/heads/qa` | Pasa | `test/core/ci/est_002_qa_runs_not_cancelled_contract_test.dart` |
| Dos fusiones en `main`, igual | Falla | Pasa | El mismo archivo |
| Una fusión y un PR no comparten grupo, y la fusión no cancela | Falla: la fusión cancela | Pasa | El mismo archivo |
| Dos cambios del mismo PR comparten grupo y el nuevo cancela al viejo | Pasa | Pasa | El mismo archivo |
| Dos PR distintos no comparten grupo | Pasa | Pasa | El mismo archivo |

La carpeta `test/core/ci/` pasa entera. El análisis y el formato terminan sin avisos.

- **Comprobado en la app:** no aplica. El cambio solo afecta a CI.
- **Comprobado al oído, si hay sonido:** no aplica.
- **Lo que no se probó:** dos fusiones seguidas en `qa`. Solo se pueden ver cuando el mantenedor las haga. Hasta entonces, el efecto está comprobado con la prueba, que aplica las reglas de GitHub al bloque pero no ejecuta GitHub.

## 6. Arreglos

| Fecha | Fallo | Causa | Arreglo | Prueba que evita que vuelva |
|---|---|---|---|---|
| Sin fallos hasta ahora | | | | |

## 7. Cierre

- [ ] Se cumplen todos los puntos de «Hecho cuando». Faltan las dos fusiones seguidas en `qa`.
- [ ] CI está en verde.
- [x] Una persona lo usó en la app. No aplica: no cambia la app.
- [x] Los textos nuevos están en español e inglés. No aplica: no hay textos de interfaz.
- [x] No queda ninguna pieza terminada sin conectar.
- [x] Los documentos relacionados están actualizados. Ningún otro documento describe la cancelación.
