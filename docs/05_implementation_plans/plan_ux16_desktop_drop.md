# Metadatos del Plan
- **ID:** PLAN-GLOBAL-UX16-2026-01
- **Título:** Entrada de archivos de escritorio
- **Fase:** Global
- **Estado:** En Progreso
- **ADR:** [Selección de adaptador](../04_adrs/0360_desktop_drop_adapter.md)
- **Documento:** [Especificación](../03_technical_specifications/DOC_UX16_DESKTOP_DROP.md)

## 1. Alcance
Integrar recepción nativa en la ventana y reutilizar la apertura de archivos.

## 2. Dependencias
Flutter fijado por el proyecto; desktop_drop 0.8.4 proporciona eventos de escritorio.

## 3. Ejecución
1. Definir caso de uso y adaptador con límites de lectura.
2. Conectar la ventana y las acciones de apertura.
3. Verificar tipos, límites y regresiones mediante pruebas y análisis.

## 4. Reversión
Revertir la integración y la dependencia; no hay cambios persistentes de formato.

## 5. Aceptación
- [ ] Audio y partituras se abren desde la ventana.
- [ ] Los archivos no admitidos se rechazan.
- [ ] CI y análisis en verde.
