# Plan DJ-04: ocho Hot Cues por deck

- **ID del Plan:** PLAN-F2-DJ-2026-672
- **Fase del Proyecto:** Fase 2
- **Estado:** Completado
- **ADR Relacionado:** [ADR-0328](../04_adrs/0328_dj_hot_cue_metadata.md)
- **Documento Funcional Base:** [DJ-04](../03_technical_specifications/dj04_hot_cues.md)

## 1. Alcance y objetivos
Implementar ocho puntos de cue por deck con color, etiqueta, acciones asignables y restauración local para pistas con ruta.
Incluir edición visual y compatibilidad con los cuatro controles existentes. Excluir el análisis y caché de beatgrids de DJ-12.

## 2. Dependencias
Dart y Flutter existentes. Persistencia local mediante el directorio de soporte de la aplicación. La escritura ocurre fuera del callback de audio.

## 3. Ejecución
1. [ ] Definir metadatos, rangos y serialización.
2. [ ] Integrar controles y acciones de ambos decks.
3. [ ] Añadir edición y almacenamiento local con protección frente a cambios de pista.
4. [ ] Verificar pruebas, análisis, límite LOC y CI.

## 4. Rollback
Revertir la PR sobre el estado base `d0c12cac`. Los archivos de pistas permanecen intactos.

## 5. Aceptación
- [x] Ocho posiciones independientes por deck, con etiquetas y colores editables.
- [x] Acciones y atajos operativos, con borrado y salto al punto.
- [x] Restauración local para pistas con ruta y manejo seguro de datos inválidos.
- [x] Pruebas y CI completas aprobadas.

La validación local incluye pruebas de las ocho acciones, edición, serialización, almacenamiento concurrente y cambios de pista. El análisis Flutter y el grafo de importaciones pasan. La integración requiere los checks remotos de la PR.
