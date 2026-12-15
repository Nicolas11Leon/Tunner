# Plan VAULT-02: corte y fundidos por clip

- ID: PLAN-F3-VAULT-2026-829
- Fase: 3
- Estado: En Progreso
- ADR: N/A; se conserva la arquitectura modular existente.
- Documento funcional: [Especificación](../03_technical_specifications/vault02_clip_fades.md)

## 1. Alcance y objetivos
Implementar corte no destructivo y fundidos lineales o exponenciales por clip en la línea de tiempo y el mixdown. Se conservan las fuentes originales. No incluye edición de curvas por arrastre.

## 2. Dependencias
Dart y Flutter existentes; sin nuevas dependencias nativas ni cambios en el hilo de audio.

## 3. Ejecución
1. Incorporar la envolvente y el corte al dominio y su serialización.
2. Aplicar la envolvente al mixdown y a la firma de caché.
3. Exponer corte y edición desde el menú del clip.
4. Validar límites, continuidad, persistencia y mezcla; ejecutar análisis y CI.

## 4. Rollback
Revertir el commit de la función. Los proyectos anteriores conservan sus valores predeterminados.

## 5. Aceptación
Corte sin modificar la fuente, fundidos audibles y persistentes, pruebas y análisis aprobados, límite de 700 líneas por archivo.
