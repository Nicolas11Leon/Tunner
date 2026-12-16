# Plan ARCH-17: hacer visibles fallos operativos con fallback

- **ID del Plan:** PLAN-FASE1-ARCH-2026-642
- **Título de la Implementación:** Registro contextual de fallos absorbidos en audio, persistencia e importación
- **Fase del Proyecto:** Fase 1
- **Estado:** Validación local y CI completados
- **ADR Relacionado:** [ADR-0302](../04_adrs/0302_arch17_observable_fallback_failures.md)
- **Documento Funcional Base:** [DOC-ARCH-17](../03_technical_specifications/arch17_observable_fallback_failures.md)

## 1. Alcance y objetivos

Mantener los fallbacks operativos que protegen las rutas offline, pero registrar con contexto los errores de operación que actualmente se convierten en fallback silencioso. El alcance prioriza la caída del isolate de transcripción WAV, la resolución de directorio de persistencia y la carga del grafo de audio DJ.

El inventario técnico clasifica las capturas restantes de estos servicios: limpieza secundaria, sondeo opcional de plataforma y resolución conservadora de symlinks no son errores de operación descartados; mantienen el resultado observable descrito en la especificación.

## 2. Dependencias y tecnología

- Reutilizar `IStudioLogger`, ya inyectado en importación y persistencia; inyectarlo opcionalmente en `DjDeckAudioService` con `NoOpStudioLogger` como valor por defecto.
- Sin paquetes nuevos ni contrato global de `Result/Failure`.
- El audio mantiene sus operaciones fuera de callbacks y el fallback offline actual.

## 3. Pasos

1. Registrar el error original y stack trace cuando falle el isolate y se active la transcripción de respaldo.
2. Registrar el fallo de `path_provider` antes de resolver el directorio temporal.
3. Registrar la indisponibilidad del grafo DJ y fallos de lectura/decodificación antes de mantener el fallback silencioso de reproducción.
4. Extraer la inferencia de extensión comprimida a un helper puro para que el servicio DJ permanezca bajo 700 LOC.
5. Añadir pruebas con logger falso para los fallbacks de audio DJ, persistencia e importación.
6. Ejecutar analyzer, pruebas focalizadas, import graph/Tarjan y CI completo.

## 4. Estrategia de rollback

Revertir los cambios de observabilidad si alteran el resultado del fallback o introducen dependencias de presentación. El registro no cambia los errores que propagan los contratos existentes.

## 5. Criterios de aceptación

- [x] Todo error operativo absorbido en las rutas modificadas se registra con componente, operación y stack trace.
- [x] Los fallbacks conservan el comportamiento actual y se distinguen de capturas secundarias de limpieza o detección de capacidades.
- [x] Las pruebas verifican fallback y logging en audio DJ, persistencia e importación, e inspeccionan stack traces.
- [x] Inventario de capturas silenciosas actualizado y justificado.
- [x] Ningún archivo fuente modificado supera 700 LOC; analyzer, regresiones, SCC y CI pasan.

CI del commit `77bfe9462438a6737e1381a6f143fc868319c576`: Tunner CI #1112 (`49174931856`) y secret scan #129 (`49174931770`) completados en verde.
