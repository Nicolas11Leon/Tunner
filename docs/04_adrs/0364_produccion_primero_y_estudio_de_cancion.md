# ADR-0364: Producción musical primero, con el Estudio de canción como centro

- **Estado:** Propuesto
- **Fecha:** 2026-12-27
- **Decisor:** Nicolás León
- **Auditoría de base:** [DOC-AUDIT-2026-004](../05_audits/2026-12-27_auditoria_integral_app_mcp_y_flujo.md)
- **Caso de uso relacionado:** [UC-873](../02_use_cases/873_uc_producir_cancion_con_instrumentos_virtuales.md)
- **Plan relacionado:** [PLAN-GLOBAL-ESTUDIO-2026-001](../05_implementation_plans/plan_estudio_de_cancion_2026.md)

---

## 1. Contexto

Tunner nació para aprender música y creció hacia la producción musical. Hoy reúne 33 módulos, pero ninguno es el lugar donde vive una canción. La auditoría encontró al menos cinco modelos distintos para guardar música, dos formatos `.tunner` que no se entienden entre sí y un servidor MCP que compone sobre una teoría con errores.

La documentación tampoco acompaña ese cambio: la carta del producto sigue describiendo una herramienta educativa, y no hay ninguna decisión escrita sobre qué va primero.

### Drivers

| Driver | Por qué pesa en la decisión |
|---|---|
| Prioridad del creador | La producción musical es hoy el objetivo principal |
| Meta a largo plazo | Una IA que componga por MCP con conocimiento musical necesita un estudio sólido sobre el que trabajar |
| Regla de funcionar sin internet | Todo lo esencial debe ejecutarse en el equipo del usuario |
| Trabajo ya hecho | Hay 33 módulos y 253 issues que deben tener sitio en el nuevo rumbo |
| Un solo mantenedor | El orden importa más que la cantidad de frentes abiertos |

---

## 2. Decisión

1. **La producción musical es la prioridad.** El aprendizaje y la práctica se mantienen y siguen mejorando.
2. **La pantalla central es el Estudio de canción:** una sola ventana con transporte, pistas, línea de tiempo, editor y asistente.
3. **Hay un único modelo de canción.** La línea de tiempo, el piano roll, la partitura, la mezcla, la exportación y el MCP trabajan sobre él.
4. **Todos los módulos mejoran a la vez,** organizados en cinco carriles. Cada fase exige un resultado a cada carril.
5. **Todo lo esencial funciona sin internet.** La única excepción es el asistente de IA conectado por MCP, que es opcional, está desactivado al instalar y pide permiso antes de enviar nada.
6. **La IA llega después de la producción.** Primero el estudio alcanza el primer nivel; luego la IA lo maneja con las mismas herramientas que una persona.
7. **La generación directa de audio** queda para el final y tendrá su propio ADR.
8. **La interfaz sale en español e inglés.**
9. **`qa` queda protegida para todos.** Un cambio solo se fusiona con CI en verde y con su documentación.

```mermaid
flowchart TB
    subgraph Local ["En el equipo del usuario, sin internet"]
        UI["Estudio de canción"]
        MOD["Modelo único de canción"]
        AUD["Motor de audio"]
        SRV["Servidor MCP"]
        HER["Herramientas: afinador, DJ, rack, práctica"]
        UI --> MOD
        HER --> MOD
        SRV --> MOD
        MOD --> AUD
    end
    subgraph Red ["Opcional, con permiso y con internet"]
        IA["Modelo de IA"]
    end
    IA -- "pide cambios por MCP" --> SRV
```

---

## 3. Alternativas y trade-offs

| Alternativa | A favor | En contra | Resultado |
|---|---|---|---|
| **Producción primero** | Responde a la prioridad del creador y da a la IA una base de calidad | La función más llamativa, la IA, tarda más en llegar | Elegida |
| Composición con IA primero | Diferencia antes al proyecto | La IA escribiría sobre acordes, ritmos y sonidos con defectos | Descartada |
| Aprendizaje primero | Es la parte con más recorrido | Aleja el proyecto de su prioridad actual | Descartada |

| Alternativa | A favor | En contra | Resultado |
|---|---|---|---|
| **Todos los módulos a la vez** | Nada queda abandonado y el estudio crece completo | Más frentes abiertos y avance más lento en cada uno | Elegida por el creador |
| Congelar los módulos que no participan en el primer hito | El primer hito llega antes | Consola DJ, rack y parte de la pedagogía quedarían parados | Descartada |
| Separarlos como extensiones | Programa principal más pequeño | Gran trabajo de arquitectura antes de mejorar nada visible | Descartada |

| Alternativa | A favor | En contra | Resultado |
|---|---|---|---|
| **Estudio de canción en una ventana** | La canción siempre está a la vista, como en los estudios profesionales | Hay que reubicar módulos y cambiar la navegación | Elegida |
| Partitura a pantalla completa | Ideal para quien lee música | Difícil para quien produce sin leer partitura | Descartada como centro; se conserva como vista |
| Conservar las pestañas | Es el cambio más barato | Sigue sin haber un lugar para la canción | Descartada |

El coste principal de la decisión es mantener muchos frentes a la vez con un solo mantenedor. Se compensa con dos reglas: **un issue activo por carril** como máximo y **una sola fusión a la vez**, siempre con CI en verde.

---

## 4. Killers

Un killer es algo capaz de hacer fracasar la decisión. Cada uno tiene una señal que lo delata y una respuesta acordada de antemano.

| Killer | Señal de alarma | Respuesta |
|---|---|---|
| Demasiados frentes abiertos | Un carril termina una fase y los demás siguen a medias | Parar trabajo nuevo hasta que todos cierren la fase |
| El modelo único rompe proyectos existentes | Un proyecto antiguo no se abre o no suena igual | Conservar los lectores antiguos y migrar siempre con copia previa |
| El estudio se convierte en otra pantalla recargada | Una persona nueva no crea su primera pista sin ayuda | Quitar controles del modo Simple antes de añadir funciones |
| La excepción de internet se extiende | Otra función empieza a necesitar conexión | Rechazar el PR; solo un ADR nuevo puede ampliar la excepción |

---

## 5. Consecuencias

### Positivas

- Hay un criterio único para ordenar los 253 issues abiertos y los nuevos.
- Lo que se corrige en la teoría musical beneficia a la vez a la app y a la IA.
- Todo lo que cree la IA se podrá ver, editar y deshacer.

### Negativas

- Varias pantallas actuales pasan a ser paneles o herramientas del estudio, y habrá que reaprender la navegación.
- Durante la fase 2 conviven el modelo nuevo y los antiguos.
- Las fusiones serán más lentas que hoy.

### Cambios en otros documentos

- La carta del producto y el protocolo de ingeniería deben recoger la nueva prioridad y la excepción de internet ([EST-008](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-008)).
- El [ADR-0363](0363_universal_simple_pro_progressive_disclosure.md), sobre el modo Simple y Pro, sigue vigente. [EST-034](../05_implementation_plans/backlog_estudio_de_cancion_2026.md#est-034) lo extiende a toda la app.

---

## 6. Cómo se verifica

- El UC-873 se completa en una versión publicada, sin ayuda y sin conexión a internet.
- Una prueba de arquitectura falla si otra parte de la app, además del asistente, abre una conexión de red.
- Cada cierre de fase incluye un resultado comprobado en los cinco carriles.
