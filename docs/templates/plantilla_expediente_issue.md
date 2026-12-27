# Template: Expediente de Issue (Plantilla Expediente)

Un expediente reúne en un solo archivo toda la historia de un issue: plan, análisis, implementación, pruebas y arreglos. Se guarda en `docs/08_expedientes/<épica>/<número de issue>_<nombre>.md` y viaja en el mismo PR que el código.

Reglas:

1. Cada etapa se escribe **antes** de empezar la siguiente.
2. Ninguna sección se borra. Si algo no aplica, se escribe «No aplica» y el motivo.
3. Las decisiones de arquitectura pasan además a un ADR, y las funciones nuevas a un caso de uso.
4. CI comprueba que el expediente existe y que ninguna sección está vacía. La revisión comprueba que lo escrito es cierto.

---

## Metadatos del Expediente

- **Issue:** `[#número y enlace]`
- **Épica, fase y carril:** `[EST-E00]` · `[Fase N]` · `[Carril]`
- **Tipo:** `[Historia | Fallo | Investigación | Documentación]`
- **Estado:** `[Plan | Análisis | Implementación | Pruebas | Arreglos | Cerrado]`
- **PR:** `[Enlace]`
- **ADR y casos de uso relacionados:** `[Enlaces o «No aplica» con el motivo]`

---

## 1. Plan

*Se escribe primero.*

- **Qué problema tiene el usuario:**
- **Qué cambiará:**
- **Qué no se va a tocar:**
- **Hecho cuando:** *criterios que otra persona pueda comprobar.*

## 2. Análisis

*Se escribe después de investigar y antes de tocar código.*

- **Estado actual y causa:** *archivo y línea, medición o captura.*
- **Piezas ya escritas que se pueden aprovechar:** *las hay sin conectar; conviene buscarlas antes de empezar.*
- **Drivers:** *lo que obliga a hacerlo y pesa en la decisión.*
- **Killers:** *lo que puede hacerlo fracasar, con su señal de alarma y la respuesta.*

| Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|
| | | | |

## 3. Diagramas

*Al menos uno de secuencia o de flujo. Se añaden los demás que correspondan según el catálogo de la [plantilla de épica](plantilla_epica.md).*

## 4. Implementación

*Se completa al terminar el código.*

- **Qué se cambió y dónde:**
- **Qué fue distinto al plan, y por qué:**
- **Constantes nuevas y su justificación:**
- **Cómo volver atrás si falla:**

## 5. Pruebas

*Se completa con los resultados reales, también los que fallaron.*

| Prueba | Antes del cambio | Después del cambio | Dónde está |
|---|---|---|---|
| | | | |

- **Comprobado en la app:** *versión, plataforma, pasos y enlace a la captura o grabación.*
- **Comprobado al oído, si hay sonido:** *quién escuchó y con qué resultado.*
- **Lo que no se probó:**

## 6. Arreglos

*Se completa si aparece un fallo durante la revisión o después de fusionar.*

| Fecha | Fallo | Causa | Arreglo | Prueba que evita que vuelva |
|---|---|---|---|---|
| | | | | |

## 7. Cierre

- [ ] Se cumplen todos los puntos de «Hecho cuando».
- [ ] CI está en verde.
- [ ] Una persona lo usó en la app.
- [ ] Los textos nuevos están en español e inglés.
- [ ] No queda ninguna pieza terminada sin conectar.
- [ ] Los documentos relacionados están actualizados.
