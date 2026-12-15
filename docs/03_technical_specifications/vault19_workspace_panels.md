# DOC-VAULT-2026-19 — Panel de activos de la bóveda

- Estado: Review
- Fecha de creación: 2026-12-15
- Última modificación: 2026-12-15
- Fase: Global
- Autor: Equipo Tunner

## 1. Resumen ejecutivo
Separar el panel de activos del modal facilita mantener búsqueda, arrastre y acciones de cada activo.

## 2. Contexto
El modal conserva lógica de varias regiones. La línea temporal ya tiene su propio panel; el listado se puede aislar de la barra de transporte.

## 3. Especificación funcional
Conservar filtros, preescucha, acciones y payload de arrastre. La búsqueda mantiene su controlador durante la vida del modal.

## 4. Diseño
El panel recibe el ViewModel, activos y tokens. El modal conserva la propiedad del controlador de búsqueda. Un límite de repintado separa el listado de la línea temporal.

## 5. Rendimiento
El límite evita repintados de regiones independientes. Las notificaciones del ViewModel siguen reconstruyendo el contenedor; no se cambia la frecuencia de audio.

## 6. Validación
Ejecutar pruebas de la bóveda, análisis estático y límite de 700 líneas.

## 7. Referencias
MediaVaultTimelinePanel y MediaVaultViewModel del proyecto.
