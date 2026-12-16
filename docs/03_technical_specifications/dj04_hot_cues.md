# DJ-04: Hot Cues configurables

- **ID del Documento:** DOC-DJ-2026-672
- **Título Oficial:** Ocho Hot Cues por deck
- **Estado:** Review
- **Fecha de Creación:** 2026-12-14
- **Última Modificación:** 2026-12-14
- **Fase Asociada:** Fase 2
- **Autor / Revisor Principal:** Mantenedor de Tunner

## 1. Resumen ejecutivo
Cada deck ofrece ocho posiciones de cue con color y etiqueta configurables.

## 2. Contexto y fundamento
Un cue identifica una posición en milisegundos de la pista. El salto usa la posición registrada y conserva la duración original.

## 3. Especificación funcional
- REQ-01. Los slots 1 a 8 son independientes para cada deck.
- REQ-02. El primer toque registra la posición y los siguientes saltan a ella.
- REQ-03. El usuario puede editar el nombre y el color, borrar el cue y asignar acciones al teclado.
- REQ-04. Las pistas con ruta local restauran sus cues al volver a cargarse.
- Los datos inválidos se omiten y las pistas sin ruta conservan sus cues durante la sesión.

## 4. Diseño técnico
El dominio conserva posiciones y metadatos sin dependencias Flutter. La infraestructura guarda un catálogo local por ruta de pista. La presentación edita metadatos y dispara acciones del controlador. Las escrituras se serializan fuera del callback de audio.

## 5. Rendimiento
El estado por deck tiene como máximo ocho slots. El acceso al callback no incorpora operaciones de archivo.

## 6. Validación
- [x] Pruebas de slots, edición, serialización y restauración.
- [x] Pruebas de interfaz, acciones y cambio de pista.
- [x] Análisis y CI.

## 7. Referencias
[UC-815](../02_use_cases/815_uc_dj04_hot_cues.md) y [ADR-0328](../04_adrs/0328_dj_hot_cue_metadata.md).
