# Template: Épica (Plantilla Épica)

Este documento define lo que debe quedar escrito antes de empezar una épica de **Tunner**, y lo que se añade al cerrarla. Se guarda en `docs/08_expedientes/<épica>/00_epica.md`.

Ninguna sección se borra. Si algo no aplica, se escribe «No aplica» y el motivo.

---

## Metadatos de la Épica

- **ID:** `EST-E[NN]`
- **Título:** `[Título conciso]`
- **Fase y carriles:** `[Fase N]` · `[Producción | Notación | DJ | Práctica y aprendizaje | Plataforma]`
- **Estado:** `[Propuesta | Aprobada | En curso | Cerrada]`
- **Issue de GitHub:** `[Enlace]`
- **Fecha de creación y de última modificación:** `AAAA-MM-DD` · `AAAA-MM-DD`

---

## 1. Objetivo

*Qué podrá hacer el usuario al cerrar la épica que hoy no puede. Dos o tres frases, sin términos internos.*

## 2. Drivers

*Lo que obliga a hacerla y lo que pesa en las decisiones: necesidades del usuario, datos medidos, reglas de la constitución, límites técnicos.*

| Driver | Evidencia | Cómo condiciona la solución |
|---|---|---|
| | | |

## 3. Killers

*Lo que puede hacerla fracasar. Cada killer lleva una señal que se pueda observar y una respuesta decidida de antemano, incluida la de parar.*

| Killer | Señal de alarma | Respuesta acordada |
|---|---|---|
| | | |

## 4. Alternativas y trade-offs

*Al menos dos alternativas reales por decisión importante. Lo que se gana y lo que se pierde con cada una. Las decisiones de arquitectura pasan además a un ADR.*

| Decisión | Alternativa | Se gana | Se pierde | Resultado |
|---|---|---|---|---|
| | | | | |

## 5. Alcance

- **Incluido:**
- **Excluido:**
- **Ya escrito y sin conectar:** *piezas que la app todavía no usa y que sirven para esta épica. La [auditoría de diciembre de 2026](../05_audits/2026-12-27_auditoria_integral_app_mcp_y_flujo.md) las lista en sus anexos.*

## 6. Diagramas

*Se incluyen todos los que ayuden a entender la épica. Los marcados como obligatorios no se pueden omitir.*

| Tipo | Para qué sirve | Obligatorio en una épica |
|---|---|---|
| Contexto (C4) | Quién usa el sistema y con qué se conecta | Sí |
| Contenedores o componentes | Qué piezas participan y cómo se reparten el trabajo | Sí |
| Caso de uso | Qué puede hacer cada actor | Sí, en cada caso de uso |
| Secuencia | En qué orden hablan las piezas | Sí, en cada caso de uso |
| Flujo | Decisiones y caminos alternativos | Sí |
| Estados | Por qué situaciones pasa un elemento, como una toma o el transporte | Si algo cambia de estado |
| Clases | Entidades del dominio y sus relaciones | Si crea o cambia el modelo |
| Entidad-relación | Qué se guarda y cómo se relaciona | Si cambia un formato guardado |
| Recorrido del usuario | Qué hace la persona en cada paso, hoy y después. Se escribe como tabla: el tipo `journey` de Mermaid dibuja caras, y el protocolo no permite pictogramas | Si cambia una pantalla |
| Cuadrante | Valor frente a esfuerzo, para ordenar issues | Si tiene más de cinco issues |
| Mapa mental | Partes de un tema amplio | Opcional |
| Línea de tiempo | Orden de hitos | Opcional |
| Ramas (gitGraph) | Cómo se integra un cambio delicado | Opcional |
| Requisitos | Qué requisito cubre cada pieza y cada prueba | Si hay requisitos medibles |
| Gantt | Fechas comprometidas | Solo si existen fechas reales |

## 7. Documentos de la épica

| Documento | Enlace | Estado |
|---|---|---|
| Documento técnico | | |
| Casos de uso | | |
| ADR | | |
| Plan de implementación | | |

## 8. Issues

| Issue | Prioridad | Tamaño | Depende de | Estado |
|---|---|---|---|---|
| | | | | |

## 9. Cierre

*Se completa al terminar.*

- **Resultado comprobado en la app:** *qué se hizo, quién lo comprobó, en qué versión y dónde están la grabación o las capturas.*
- **Drivers:** *cuáles quedaron resueltos y cuáles no.*
- **Killers:** *cuáles aparecieron y qué se hizo.*
- **Lo que queda pendiente:** *issues nuevos creados.*
