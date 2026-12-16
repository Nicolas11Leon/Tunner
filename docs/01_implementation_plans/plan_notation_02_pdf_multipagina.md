# Plan NOTATION-02: PDF multipágina y repeticiones

- **ID:** PLAN-4-NOTATION02-2026-01
- **Fase:** 4; **Estado:** En progreso
- **ADR:** [PDF y repeticiones](../04_adrs/adr_notation_02_pdf_pages_repeats.md)
- **Documento funcional:** [Especificación](../03_technical_specifications/notation_02_pdf_multipagina.md)

## 1. Alcance y objetivos

### 1.1 Objetivo primario
Importar páginas vectoriales en el orden del árbol PDF, con rango inclusivo y política de repeticiones explícita.

### 1.2 Límites
Incluye opciones, detección conservadora, reconstrucción y pruebas. Polifonía y sistemas acoplados se tratan en #876; casillas, saltos y PDF raster quedan fuera.

## 2. Dependencias y tecnologías
Adoptar dart_pdf_reader 2.2.0 (Apache-2.0, Dart puro) para interpretar el índice y los objetos comprimidos. Usar archive para inflar el contenido musical con límites explícitos. El reconocimiento no pertenece al bucle de audio; importación extensa puede afectar al hilo de trabajo.

## 3. Plan de ejecución
1. Dominio: opciones, marcas serializables y expansión acotada.
2. Datos: validar xref clásico, xref comprimido, objetos comprimidos y revisión incremental con fixtures verificables, mantener límites de descompresión y procesar cada página en orden.
3. Presentación: conectar controles accesibles al flujo de importación.
4. Verificación: fixtures multipágina, selección, signos, expansión y regresiones; ejecutar análisis y pruebas disponibles.

## 4. Rollback
Revertir el commit sobre `a3098801`; no requiere migración de datos externa.

## 5. Criterios de aceptación
Páginas y contenidos en orden; límite de rango validado; signos y política verificables; sin servicios externos; pruebas y documentación actualizadas. La aprobación de mantenedor corresponde al proceso de revisión del PR.

## Presupuesto estructural del lector

Integrar una copia local identificada de dart_pdf_reader 2.2.0 con un presupuesto por documento que acompaña al lector de acceso aleatorio. Aplicar la misma contabilidad durante la decodificación del índice, los objetos comprimidos, las páginas y los formularios. Validar conteos de objetos antes de reservar listas, controlar profundidad y detectar referencias repetidas. Probar con índices y objetos válidos y cuotas de unos pocos bytes.
