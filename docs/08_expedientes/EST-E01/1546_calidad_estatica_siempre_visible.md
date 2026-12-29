# Expediente 1546: que el análisis, el formato y el tamaño se vean aunque falle una prueba

## Metadatos del Expediente

- **Issue:** [#1546](https://github.com/Nicolas11Leon/Tunner/issues/1546) (EST-001)
- **Épica, fase y carril:** [EST-E01 (#1536)](https://github.com/Nicolas11Leon/Tunner/issues/1536) · EST Fase 0 · Carril Plataforma
- **Tipo:** Fallo
- **Estado:** Pruebas
- **PR:** [#1641](https://github.com/Nicolas11Leon/Tunner/pull/1641)
- **ADR y casos de uso relacionados:** [ADR 0217](../../04_adrs/0217_ci_linux_only_runners.md) (trabajos de CI en Linux), [ADR 0291](../../04_adrs/0291_arch21_loc_limit_changed_sources_ci.md) (límite de 700 líneas). No hay ADR nuevo: se comprueba lo mismo que antes; solo cambia cuándo se ejecuta.

---

## 1. Plan

- **Qué problema tiene el usuario:** cuando falla una prueba, CI no dice si además hay errores de análisis, de formato o de tamaño. Se corrige la prueba, se vuelve a subir el cambio y entonces aparece el siguiente error.
- **Qué cambiará:** el análisis, el formato, el tamaño y los guiones se comprueban en un trabajo propio que no espera a las pruebas. La cobertura queda en otro, que sí las espera. El control que ya existía, «Flutter Analyze, Test & Coverage», pasa a resumir los tres: verde solo si todos pasan, rojo si alguno falla.
- **Qué no se va a tocar:** los cuatro grupos de pruebas, el umbral de cobertura, el límite de 700 líneas, las reglas del análisis y los trabajos de compilación, integración y MCP. La cancelación de ejecuciones es el [#1547](https://github.com/Nicolas11Leon/Tunner/issues/1547).
- **Hecho cuando:**
  - con una prueba rota, el análisis, el formato y el tamaño se ejecutan y muestran su resultado;
  - la cobertura se calcula cuando pasan los cuatro grupos;
  - si falla cualquiera de los tres trabajos, el control resumen queda en rojo, no omitido.

## 2. Análisis

### Estado actual y causa

El trabajo `ci-quality-gate` reúne todas las comprobaciones y declara `needs: [prep-native-dsp, test-shard]` (`.github/workflows/ci.yml:290-292`). GitHub omite un trabajo cuando falla uno de los que necesita. Con una sola prueba rota no se ejecuta nada de lo que contiene.

De ese trabajo, solo la cobertura necesita los resultados de las pruebas. El análisis, el formato, el tamaño y los guiones leen el código fuente.

Últimas 100 ejecuciones terminadas de `Tunner CI Pipeline`, del 18 al 28 de diciembre de 2026:

| Grupos de pruebas | Ejecuciones | Control de calidad |
|---|---|---|
| Alguno falla | 44 | Omitido en las 44 |
| Todos pasan | 7 | Se ejecuta: 2 en verde y 5 en rojo |
| Cancelada antes de terminar | 48 | Cancelado, omitido o sin crear |
| Omitidos, porque falló antes otro trabajo | 1 | Omitido |

En las cinco en rojo con las pruebas en verde, el fallo estaba en este trabajo. Con una prueba rota no se habría visto.

Hay un segundo escalón: dentro del trabajo, los pasos van en cadena. Si falla el tamaño, el formato y el análisis se saltan.

- **Piezas ya escritas que se pueden aprovechar:** todos los pasos existen; se reparten sin reescribirlos. `flutter analyze` y `dart format` funcionan sin la biblioteca nativa: se comprobó en una copia limpia, sin carpeta `build/`.
- **Drivers:**
  - Para proteger `qa` ([EST-005](https://github.com/Nicolas11Leon/Tunner/issues/1550)) hace falta un control que diga la verdad en todas las ejecuciones.
  - La protección de rama de GitHub da por correcto un trabajo omitido. Si el control se omite, no frena nada.
- **Killers:**
  - *Que el control resumen también se omita.* Señal: aparece en gris con una prueba rota. Respuesta: `if: always()`.
  - *Que alguien dependa del nombre «Flutter Analyze, Test & Coverage».* Señal: falla `a2_us_0_4_ci_pipeline_contract_test.dart`. Respuesta: el nombre y el identificador `ci-quality-gate` se conservan, con el mismo significado.
  - *Que un fallo del análisis esconda la cobertura.* Señal: la cobertura no se calcula con los cuatro grupos en verde. Respuesta: la cobertura solo depende de las pruebas.

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| Tres trabajos: calidad estática, cobertura y resumen | Cada resultado se ve por separado y el control conserva nombre y significado | Un trabajo más, de unos segundos | Elegida |
| Poner `if: always()` al trabajo actual | Una línea | Sin los informes de los grupos, la cobertura fallaría y taparía el resto; además seguiría esperando a las pruebas | Descartada |
| Dos trabajos, sin resumen | Más corto | El nombre del control dejaría de ser cierto y EST-005 tendría que exigir varios | Descartada |
| Repetir el análisis en cada grupo de pruebas | No hay trabajos nuevos | Cuatro veces el mismo análisis, y seguiría detrás de las pruebas | Descartada |

## 3. Diagramas

Antes del cambio:

```mermaid
flowchart LR
    N[Compilar motor nativo] --> P[Cuatro grupos de pruebas]
    P -- pasan --> Q[Análisis, formato, tamaño, guiones y cobertura]
    P -- falla uno --> O[Omitido: no se sabe nada más]
```

Después del cambio:

```mermaid
flowchart LR
    S[Calidad estática: tamaño, formato, análisis y guiones] --> R{Flutter Analyze, Test & Coverage}
    N[Compilar motor nativo] --> P[Cuatro grupos de pruebas]
    P -- pasan --> C[Cobertura] --> R
    P -- falla uno --> R
    R -- los tres pasan --> V[Verde]
    R -- alguno falla o se omite --> X[Rojo]
```

## 4. Implementación

- **Qué se cambió y dónde:**
  - `.github/workflows/ci.yml`: el trabajo `ci-quality-gate` se reparte en tres. `static-quality` comprueba tamaño, formato, análisis y guiones sin esperar a nadie. `coverage` espera a los cuatro grupos de pruebas, une sus informes y aplica el umbral. `ci-quality-gate` conserva su identificador y su nombre, y solo queda en verde si los otros dos y las pruebas terminan bien.
  - Dentro de `static-quality`, cada comprobación se ejecuta aunque falle la anterior. El formato y el análisis necesitan además que se hayan instalado las dependencias.
  - Los 15 pasos del trabajo anterior siguen iguales. Solo cambia la descarga del código en `coverage`, que ya no trae el historial porque no lo usa.
  - `test/core/ci/est_001_static_quality_contract_test.dart` (nuevo): comprueba esa estructura y ejecuta el guion del control final con sus diez combinaciones de resultados.
  - `docs/05_architecture_thesis/TESIS_ARQUITECTURA_IA_TUNNER.md`, sección 6.2: describe los trabajos nuevos. Además decía que el análisis usaba `--no-fatal-infos`, que ya no era cierto.
- **Qué fue distinto al plan, y por qué:** nada en el flujo. La prueba ganó una comprobación en la revisión: que cada variable del control final traiga el resultado de su propio trabajo.
- **Constantes nuevas y su justificación:** `timeout-minutes: 2` en el control final, que solo compara tres palabras. Los otros dos conservan los 10 minutos del trabajo anterior.
- **Cómo volver atrás si falla:** revertir el commit. No afecta a la app.

## 5. Pruebas

| Prueba | Antes del cambio | Después del cambio | Dónde está |
|---|---|---|---|
| La calidad estática no espera a nadie y reúne tamaño, formato, análisis y guiones | Falla: el trabajo no existe | Pasa | `test/core/ci/est_001_static_quality_contract_test.dart` |
| Cada comprobación se ejecuta aunque falle la anterior | Falla | Pasa | El mismo archivo |
| La cobertura espera a las pruebas, no al análisis, y exige el 70 % | Falla | Pasa | El mismo archivo |
| El control final se ejecuta siempre y necesita los tres trabajos | Falla: se omite | Pasa | El mismo archivo |
| El control final solo termina bien con los tres resultados en `success` | Falla | Pasa | El mismo archivo |
| El control conserva su identificador y su nombre | Pasa | Pasa | El mismo archivo |

El archivo tiene nueve pruebas: antes del cambio fallan ocho y después pasan todas. La carpeta `test/core/ci/` pasa entera. El análisis y el formato terminan sin avisos.

Además se estropeó el flujo a propósito de once maneras, una cada vez: quitar `always()`, dar por bueno un trabajo omitido, volver a encadenar el análisis, bajar el umbral de cobertura y otras parecidas. Las pruebas detectan las once.

- **Comprobado en la app:** no aplica. El cambio solo afecta a CI.
- **Comprobado al oído, si hay sonido:** no aplica.
- **Lo que no se probó:** el flujo en GitHub con una prueba rota a propósito. La propia ejecución del PR enseña los tres trabajos nuevos; el caso rojo solo está comprobado aquí, con el guion y con la estructura del flujo.

## 6. Arreglos

| Fecha | Fallo | Causa | Arreglo | Prueba que evita que vuelva |
|---|---|---|---|---|
| 2026-12-28 | La prueba no notaba que una variable del control final leyera el resultado de otro trabajo | Solo comprobaba el guion, no de dónde salen sus variables | Se compara cada variable con su trabajo | «el paso final termina en 0 con tres success…» |

## 7. Cierre

- [ ] Se cumplen todos los puntos de «Hecho cuando». Falta verlos en GitHub.
- [ ] CI está en verde.
- [x] Una persona lo usó en la app. No aplica: no cambia la app.
- [x] Los textos nuevos están en español e inglés. No aplica: no hay textos de interfaz.
- [x] No queda ninguna pieza terminada sin conectar.
- [x] Los documentos relacionados están actualizados.
